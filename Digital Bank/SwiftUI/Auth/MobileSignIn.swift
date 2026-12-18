//
//  MobileSignIn.swift
//  Digital Bank
//
//  Extra sign-in methods: OAuth 2 (built-in server) and Keycloak SSO (Authorization Code with PKCE in a system
//  browser sheet), and a web sign-in for the other sign-in options. Every method ends with the normal bank bearer token.
//

import Foundation
import AuthenticationServices
import CryptoKit
import UIKit

/// One sign-in method as described by GET api/v1/auth/options.
struct SignInMethod: Decodable {
    let enabled: Bool?
    let label: String?
    let clientId: String?
    let authorizationEndpoint: String?
    let tokenEndpoint: String?
    let exchangeEndpoint: String?
    let scope: String?
    let url: String?

    var isOn: Bool { enabled ?? false }
}

struct SignInOptions: Decodable {
    let redirectUri: String?
    let oauth2: SignInMethod?
    let sso: SignInMethod?
    let web: SignInMethod?
}

enum MobileSignIn {

    private static let scheme = "digitalbank"
    private static let session = URLSession(configuration: .default)

    // MARK: Options

    /// nil when the server is older and has no sign-in options (the extra buttons then stay hidden).
    static func options() async -> SignInOptions? {
        guard let url = URL(string: AppConfig.baseURL + "api/v1/auth/options") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("ios", forHTTPHeaderField: "X-Client-Platform")
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(SignInOptions.self, from: data)
    }

    // MARK: OAuth 2 / SSO (browser sheet + PKCE)

    enum Kind { case oauth2, sso }

    /// Opens the identity provider in a system browser sheet and returns the bank token.
    @MainActor
    static func signIn(kind: Kind, options: SignInOptions) async -> ApiResult<AuthResponse> {
        let method = kind == .sso ? options.sso : options.oauth2
        guard let m = method, m.isOn,
              let authorize = m.authorizationEndpoint, let tokenEndpoint = m.tokenEndpoint,
              let exchange = m.exchangeEndpoint, let clientId = m.clientId,
              var comps = URLComponents(string: authorize) else {
            return .failure(BankError(message: "This sign-in method is not available from the server.", httpCode: nil))
        }
        let redirect = options.redirectUri ?? "digitalbank://oauth/callback"
        let verifier = randomString(bytes: 48), state = randomString(bytes: 16), nonce = randomString(bytes: 16)
        var items = comps.queryItems ?? []
        items += [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientId),
            URLQueryItem(name: "redirect_uri", value: redirect),
            URLQueryItem(name: "scope", value: m.scope ?? "openid profile email"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "nonce", value: nonce),
            URLQueryItem(name: "code_challenge", value: challenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        comps.queryItems = items
        guard let url = comps.url else {
            return .failure(BankError(message: "The sign-in address is not valid.", httpCode: nil))
        }

        let callback: URL
        switch await WebAuthRunner.run(url: url) {
        case .failure(let error): return .failure(error)
        case .success(let u): callback = u
        }
        let params = queryItems(of: callback)
        if params["error"] != nil { return .failure(BankError(message: "Sign-in was cancelled.", httpCode: nil)) }
        guard let code = params["code"], params["state"] == state else {
            return .failure(BankError(message: "The sign-in response did not match the request. Please try again.", httpCode: nil))
        }

        // 1. code + verifier -> tokens (identity provider)
        let tokens: ApiResult<[String: Any]> = await postForm(tokenEndpoint, [
            "grant_type": "authorization_code", "code": code, "client_id": clientId,
            "redirect_uri": redirect, "code_verifier": verifier,
        ])
        guard case .success(let t) = tokens else {
            if case .failure(let e) = tokens { return .failure(e) }
            return .failure(BankError(message: "Sign-in failed.", httpCode: nil))
        }
        // 2. identity token -> bank token
        var form: [String: String] = [:]
        if kind == .sso {
            guard let access = t["access_token"] as? String else {
                return .failure(BankError(message: "The identity provider did not return the expected tokens.", httpCode: nil))
            }
            form["access_token"] = access
        } else {
            guard let idToken = t["id_token"] as? String else {
                return .failure(BankError(message: "The identity provider did not return the expected tokens.", httpCode: nil))
            }
            form["id_token"] = idToken
            form["nonce"] = nonce
        }
        return await bankToken(exchange, form)
    }

    // MARK: Web sign-in (other sign-in options)

    /// Shows the web sign-in options (dynamic fields, two-page, security question, image code, ...) in a browser sheet.
    @MainActor
    static func signInWeb(options: SignInOptions) async -> ApiResult<AuthResponse> {
        guard let m = options.web, m.isOn, let urlText = m.url, let url = URL(string: urlText),
              let exchange = m.exchangeEndpoint else {
            return .failure(BankError(message: "More sign-in options are not available from the server.", httpCode: nil))
        }
        switch await WebAuthRunner.run(url: url) {
        case .failure(let error): return .failure(error)
        case .success(let callback):
            guard let code = queryItems(of: callback)["code"] else {
                return .failure(BankError(message: "Sign-in was cancelled.", httpCode: nil))
            }
            return await bankToken(exchange, ["code": code])
        }
    }

    // MARK: Helpers

    private static func bankToken(_ endpoint: String, _ form: [String: String]) async -> ApiResult<AuthResponse> {
        let result: ApiResult<[String: Any]> = await postForm(endpoint, form)
        switch result {
        case .failure(let e): return .failure(e)
        case .success(let body):
            guard let data = try? JSONSerialization.data(withJSONObject: body),
                  let auth = try? JSONDecoder().decode(AuthResponse.self, from: data), auth.authToken != nil else {
                return .failure(BankError(message: "The server did not return a sign-in token.", httpCode: nil))
            }
            return .success(auth)
        }
    }

    private static func postForm(_ endpoint: String, _ form: [String: String]) async -> ApiResult<[String: Any]> {
        guard let url = URL(string: endpoint) else {
            return .failure(BankError(message: "The sign-in address is not valid.", httpCode: nil))
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("ios", forHTTPHeaderField: "X-Client-Platform")
        request.httpBody = form.map { "\(encode($0.key))=\(encode($0.value))" }.joined(separator: "&").data(using: .utf8)
        do {
            let (data, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            if (200..<300).contains(code) { return .success(object) }
            let message = (object["message"] as? String) ?? (object["error_description"] as? String) ?? "Sign-in failed."
            return .failure(BankError(message: message, httpCode: code))
        } catch {
            return .failure(BankError(message: "Server is not available. Please check your internet connection.", httpCode: nil))
        }
    }

    private static func encode(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")) ?? s
    }

    private static func queryItems(of url: URL) -> [String: String] {
        var out: [String: String] = [:]
        for item in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [] {
            if let v = item.value { out[item.name] = v }
        }
        return out
    }

    private static func randomString(bytes: Int) -> String {
        var data = Data(count: bytes)
        let status = data.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, bytes, $0.baseAddress!) }
        if status != errSecSuccess { data = Data((0..<bytes).map { _ in UInt8.random(in: 0...255) }) }
        return base64url(data)
    }

    private static func challenge(for verifier: String) -> String {
        base64url(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    private static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Runs one ASWebAuthenticationSession and returns the digitalbank:// URL it was redirected to.
private final class WebAuthRunner: NSObject, ASWebAuthenticationPresentationContextProviding {

    private static var current: WebAuthRunner?
    private var session: ASWebAuthenticationSession?

    @MainActor
    static func run(url: URL) async -> ApiResult<URL> {
        let runner = WebAuthRunner()
        current = runner          // keep alive while the sheet is open
        defer { current = nil }
        return await withCheckedContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "digitalbank") { callback, error in
                if let callback = callback {
                    continuation.resume(returning: .success(callback))
                } else if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin {
                    continuation.resume(returning: .failure(BankError(message: "Sign-in was cancelled.", httpCode: nil)))
                } else {
                    continuation.resume(returning: .failure(BankError(message: "Sign-in could not be completed.", httpCode: nil)))
                }
            }
            session.presentationContextProvider = runner
            session.prefersEphemeralWebBrowserSession = true   // always ask for credentials, no shared Safari cookies
            runner.session = session
            if !session.start() {
                continuation.resume(returning: .failure(BankError(message: "Could not open the sign-in page.", httpCode: nil)))
            }
        }
    }

    // Called by the system on the main thread.
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow }) ?? ASPresentationAnchor()
    }
}
