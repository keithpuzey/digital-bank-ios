//
//  SessionStore.swift
//  Digital Bank
//
//  Auth token (Keychain) + signed-in user details. iOS equivalent of the Android SessionStore.
//

import Foundation
import Security

extension Notification.Name {
    /// Posted when the server rejected the token (HTTP 401): the UI returns to the login screen.
    static let sessionExpired = Notification.Name("DigitalBank.sessionExpired")
}

final class SessionStore {

    static let shared = SessionStore()

    private let service = "xyz.digitalbank.demo.session"
    private let tokenAccount = "authToken"
    private let defaults = UserDefaults.standard
    private let expiresKey = "session.expiresAtMillis"
    private let usernameKey = "loggedinuseremail"
    private let userIdKey = "session.userId"

    private let lock = NSLock()

    // MARK: Token

    var token: String? {
        lock.lock(); defer { lock.unlock() }
        return keychainRead()
    }

    /// Milliseconds since 1970 when the token expires, or 0 if unknown.
    var expiresAtMillis: Double {
        defaults.double(forKey: expiresKey)
    }

    var hasSession: Bool {
        guard let t = token else { return false }
        return !t.isEmpty
    }

    func saveToken(_ token: String, expiresAtMillis: Double) {
        lock.lock(); defer { lock.unlock() }
        keychainWrite(token)
        defaults.set(expiresAtMillis, forKey: expiresKey)
    }

    /// Stores the token of a login / refresh response. Returns false if the response has no token.
    @discardableResult
    func store(_ auth: AuthResponse?) -> Bool {
        guard let auth = auth, let token = auth.authToken, !token.isEmpty else { return false }
        saveToken(token, expiresAtMillis: SessionStore.expiresAtMillis(of: auth, now: Date()))
        // Keep the legacy UIKit screens working (they read this key).
        defaults.set(token, forKey: "authToken")
        return true
    }

    /// Prefers the relative expiresIn (immune to device clock skew), then the absolute expiresAt; 0 if unknown.
    static func expiresAtMillis(of auth: AuthResponse, now: Date) -> Double {
        if let seconds = auth.expiresIn, seconds > 0 {
            return now.timeIntervalSince1970 * 1000 + seconds * 1000
        }
        if let text = auth.expiresAt, !text.isEmpty {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = iso.date(from: text) { return date.timeIntervalSince1970 * 1000 }
            iso.formatOptions = [.withInternetDateTime]
            if let date = iso.date(from: text) { return date.timeIntervalSince1970 * 1000 }
        }
        return 0
    }

    // MARK: User

    var username: String? { defaults.string(forKey: usernameKey) }

    var userId: Int? {
        let value = defaults.integer(forKey: userIdKey)
        return value > 0 ? value : nil
    }

    func saveUsername(_ username: String) {
        defaults.set(username, forKey: usernameKey)
    }

    func saveUser(id: Int?, username: String) {
        defaults.set(username, forKey: usernameKey)
        if let id = id { defaults.set(id, forKey: userIdKey) }
    }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        keychainDelete()
        defaults.removeObject(forKey: expiresKey)
        defaults.removeObject(forKey: userIdKey)
        defaults.removeObject(forKey: "authToken")
        defaults.set(false, forKey: "isUserLogedIn")
    }

    // MARK: Keychain

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: tokenAccount
        ]
    }

    private func keychainRead() -> String? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func keychainWrite(_ value: String) {
        keychainDeleteUnlocked()
        var query = baseQuery()
        query[kSecValueData as String] = Data(value.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    private func keychainDelete() {
        keychainDeleteUnlocked()
    }

    private func keychainDeleteUnlocked() {
        SecItemDelete(baseQuery() as CFDictionary)
    }
}
