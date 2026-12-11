//
//  AppConfig.swift
//  Digital Bank
//
//  Server URLs (iOS equivalent of the Android ConstantsManager).
//

import Foundation

enum AppConfig {

    static let defaultBaseURL = "https://dev.dbankdemo.com/bank/"
    static let defaultMockURL = "https://dbmobile322871.mock.blazemeter.com/"

    private static let baseKey = "app_constants.base_url"
    private static let mockKey = "app_constants.mock_url"

    // Old cleartext defaults that may still be stored on upgraded installs: treat them as "use the new default".
    private static let legacyBaseURL = "http://dbankdemo.com/bank/"
    private static let legacyMockURL = "http://dbmobile322871.mock.blazemeter.com/"

    static var baseURL: String {
        get {
            var url = UserDefaults.standard.string(forKey: baseKey) ?? defaultBaseURL
            if url == legacyBaseURL { url = defaultBaseURL }
            if !url.hasSuffix("/") { url += "/" }
            return url
        }
        set {
            var url = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !url.hasSuffix("/") { url += "/" }
            UserDefaults.standard.set(url, forKey: baseKey)
            AppConst.baseurl = url
        }
    }

    static var mockURL: String {
        get {
            let url = UserDefaults.standard.string(forKey: mockKey) ?? defaultMockURL
            return url == legacyMockURL ? defaultMockURL : url
        }
        set {
            UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: mockKey)
            AppConst.MockUrl = mockURL
        }
    }

    /// Base URL without the trailing "/bank" (used for the web finance dashboard).
    static var homeURL: String {
        var url = baseURL
        if url.hasSuffix("/") { url.removeLast() }
        if url.hasSuffix("/bank") { url.removeLast("/bank".count) }
        return url
    }

    static func resetToDefaults() {
        baseURL = defaultBaseURL
        mockURL = defaultMockURL
    }

    /// Keeps the legacy UIKit screens (ATM locator, etc.) on the same server settings.
    static func syncLegacyConstants() {
        AppConst.baseurl = baseURL
        AppConst.MockUrl = mockURL
    }

    static func isValidURL(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else { return false }
        return (scheme == "http" || scheme == "https") && url.host != nil
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    static var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
