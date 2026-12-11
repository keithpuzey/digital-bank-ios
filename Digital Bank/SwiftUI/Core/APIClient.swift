//
//  APIClient.swift
//  Digital Bank
//
//  Bank API v1 client: Bearer token, token refresh (5 minutes before expiry), 401 -> session expired,
//  X-Client-Platform / X-Client-Version headers (same behaviour as the Android AuthInterceptor).
//

import Foundation

struct BankError: Error {
    let message: String
    let httpCode: Int?

    /// HTTP 401: handled globally (session cleared, user sent to login) - screens should not show it.
    var isSessionExpired: Bool { httpCode == 401 }
}

enum ApiResult<T> {
    case success(T)
    case failure(BankError)

    var value: T? {
        if case .success(let v) = self { return v }
        return nil
    }

    var error: BankError? {
        if case .failure(let e) = self { return e }
        return nil
    }
}

private actor RefreshCoordinator {
    private var inFlight: Task<Void, Never>?

    func run(_ work: @escaping @Sendable () async -> Void) async {
        if let task = inFlight {
            await task.value
            return
        }
        let task = Task { await work() }
        inFlight = task
        await task.value
        inFlight = nil
    }
}

final class APIClient {

    static let shared = APIClient()

    private static let refreshWindowMillis: Double = 5 * 60 * 1000
    private static let authPath = "api/v1/auth"
    private static let refreshPath = "api/v1/auth/refresh"
    private static let registerPath = "api/v1/register"

    private let session: URLSession
    private let refresher = RefreshCoordinator()
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        session = URLSession(configuration: config)
    }

    // MARK: Public helpers

    /// Encodes a request body (nil on failure).
    func json<B: Encodable>(_ value: B) -> Data? {
        try? encoder.encode(value)
    }

    func call<T: Decodable>(_ method: String,
                            _ path: String,
                            query: [URLQueryItem] = [],
                            body: Data? = nil,
                            idempotencyKey: String? = nil,
                            authorization: String? = nil,
                            fallback: String = "Something went wrong. Please try again.") async -> ApiResult<T> {
        switch await send(method, path, query: query, body: body, idempotencyKey: idempotencyKey,
                          authorization: authorization, accept: "application/json", fallback: fallback) {
        case .failure(let error):
            return .failure(error)
        case .success(let data):
            do {
                return .success(try decoder.decode(T.self, from: data))
            } catch {
                return .failure(BankError(message: fallback, httpCode: nil))
            }
        }
    }

    func callVoid(_ method: String,
                  _ path: String,
                  query: [URLQueryItem] = [],
                  body: Data? = nil,
                  idempotencyKey: String? = nil,
                  authorization: String? = nil,
                  fallback: String = "Something went wrong. Please try again.") async -> ApiResult<Void> {
        switch await send(method, path, query: query, body: body, idempotencyKey: idempotencyKey,
                          authorization: authorization, accept: "application/json", fallback: fallback) {
        case .failure(let error): return .failure(error)
        case .success: return .success(())
        }
    }

    func callData(_ method: String,
                  _ path: String,
                  query: [URLQueryItem] = [],
                  accept: String,
                  fallback: String = "Something went wrong. Please try again.") async -> ApiResult<Data> {
        await send(method, path, query: query, body: nil, idempotencyKey: nil, authorization: nil,
                   accept: accept, fallback: fallback)
    }

    static func newIdempotencyKey() -> String { UUID().uuidString }

    // MARK: Core

    private func send(_ method: String,
                      _ path: String,
                      query: [URLQueryItem],
                      body: Data?,
                      idempotencyKey: String?,
                      authorization: String?,
                      accept: String,
                      fallback: String) async -> ApiResult<Data> {

        guard var components = URLComponents(string: AppConfig.baseURL + path) else {
            return .failure(BankError(message: "Invalid server address. Check Settings > Server URLs.", httpCode: nil))
        }
        let items = query.filter { $0.value != nil }
        if !items.isEmpty { components.queryItems = items }
        guard let url = components.url else {
            return .failure(BankError(message: "Invalid server address. Check Settings > Server URLs.", httpCode: nil))
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue("ios", forHTTPHeaderField: "X-Client-Platform")
        request.setValue(AppConfig.appVersion, forHTTPHeaderField: "X-Client-Version")
        if let body = body {
            request.httpBody = body
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        } else if method == "POST" || method == "PUT" {
            request.httpBody = Data()
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }
        if let key = idempotencyKey {
            request.setValue(key, forHTTPHeaderField: "Idempotency-Key")
        }

        var tokenUsed: String?
        if let explicit = authorization {
            request.setValue(explicit, forHTTPHeaderField: "Authorization")
        } else if !isPublic(path), var token = SessionStore.shared.token {
            if path != APIClient.refreshPath {
                token = await refreshIfExpiringSoon(current: token)
            }
            tokenUsed = token
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failure(BankError(message: fallback, httpCode: nil))
            }
            if (200..<300).contains(http.statusCode) {
                return .success(data)
            }
            if http.statusCode == 401, let used = tokenUsed {
                expireSession(rejectedToken: used)
            }
            let message = APIClient.message(fromBody: data) ?? fallback
            return .failure(BankError(message: message, httpCode: http.statusCode))
        } catch let error as URLError where error.code == .cancelled {
            return .failure(BankError(message: "Cancelled", httpCode: nil))
        } catch {
            return .failure(BankError(message: "Server is not available. Please check your internet connection.", httpCode: nil))
        }
    }

    private func isPublic(_ path: String) -> Bool {
        path == APIClient.authPath || path == APIClient.registerPath
    }

    private func refreshIfExpiringSoon(current: String) async -> String {
        let expiresAt = SessionStore.shared.expiresAtMillis
        let now = Date().timeIntervalSince1970 * 1000
        if expiresAt <= 0 || expiresAt - now > APIClient.refreshWindowMillis {
            return SessionStore.shared.token ?? current
        }
        await refresher.run { [weak self] in
            await self?.performRefresh()
        }
        return SessionStore.shared.token ?? current
    }

    private func performRefresh() async {
        // Another caller may already have refreshed.
        let expiresAt = SessionStore.shared.expiresAtMillis
        let now = Date().timeIntervalSince1970 * 1000
        if expiresAt > 0, expiresAt - now > APIClient.refreshWindowMillis { return }
        guard let token = SessionStore.shared.token else { return }

        let result: ApiResult<AuthResponse> = await call("POST", APIClient.refreshPath,
                                                         authorization: "Bearer \(token)")
        switch result {
        case .success(let auth):
            SessionStore.shared.store(auth)
        case .failure(let error):
            if error.isSessionExpired { expireSession(rejectedToken: token) }
        }
    }

    private func expireSession(rejectedToken: String) {
        // Ignore 401s for a token that has already been replaced (e.g. by a new login).
        guard let current = SessionStore.shared.token, current == rejectedToken else { return }
        SessionStore.shared.clear()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .sessionExpired, object: nil)
        }
    }

    // MARK: Error messages

    /// Extracts {"message": "..."} or joins an array of messages; nil when the body carries nothing usable.
    static func message(fromBody data: Data) -> String? {
        guard !data.isEmpty, let root = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return nil
        }
        if let object = root as? [String: Any] {
            if let text = object["message"] as? String, !text.isEmpty { return text }
            if let list = object["message"] as? [Any] { return join(list) }
            return nil
        }
        if let list = root as? [Any] { return join(list) }
        if let text = root as? String, !text.isEmpty { return text }
        return nil
    }

    private static func join(_ list: [Any]) -> String? {
        let messages: [String] = list.compactMap { element in
            if let text = element as? String { return text }
            if let object = element as? [String: Any], let text = object["message"] as? String { return text }
            return nil
        }
        return messages.isEmpty ? nil : messages.joined(separator: "\n")
    }
}
