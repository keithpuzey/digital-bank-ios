//
//  AppState.swift
//  Digital Bank
//
//  Navigation + session state of the app shell (Android Nav / AppShell / Destination).
//

import SwiftUI

/// Bottom navigation tabs. Raw value = position; `id` = stable accessibility id (nav_home ... nav_atms).
enum Tab: Int, CaseIterable, Identifiable {
    case home, accounts, pay, plan, atms

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .accounts: return "Accounts"
        case .pay: return "Pay"
        case .plan: return "Plan"
        case .atms: return "ATMs"
        }
    }

    var icon: String {
        switch self {
        case .home: return DBIcon.home
        case .accounts: return DBIcon.accounts
        case .pay: return DBIcon.send
        case .plan: return DBIcon.plan
        case .atms: return DBIcon.atm
        }
    }

    var accessibilityId: String {
        switch self {
        case .home: return "nav_home"
        case .accounts: return "nav_accounts"
        case .pay: return "nav_pay"
        case .plan: return "nav_plan"
        case .atms: return "nav_atms"
        }
    }
}

/// Every pushable screen. `tab` = the tab it lives under (nil = opened on top of the current tab).
enum Route: Hashable {
    case sendMoney
    case sendMoneyHistory
    case billPay
    case transfer
    case depositWithdraw
    case goals
    case budgets
    case recurring
    case statements
    case financialDashboard
    case cards
    case loans
    case disputes(transactionId: Int?)
    case notifications
    case settings
    case about
    case serverUrls
    case pinSetup
    case loanPayment(LoanAccount)
    case loanApplicationDetail(LoanApplication)
    case loanOptions
    case loanCalculator
    case businessFlow
    case businessThankYou

    var tab: Tab? {
        switch self {
        case .sendMoney, .sendMoneyHistory, .billPay, .transfer, .depositWithdraw: return .pay
        case .goals, .budgets, .recurring, .statements, .financialDashboard: return .plan
        default: return nil
        }
    }
}

/// A transient message shown at the bottom (Android Snackbar).
struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

final class AppState: ObservableObject {

    @Published var isSignedIn = false
    @Published var tab: Tab = .home
    @Published var paths: [Tab: [Route]] = [:]
    @Published var unreadCount = 0
    @Published var toast: ToastMessage?
    @Published var showProfileMenu = false
    /// Account the Accounts tab should select when it appears (Nav.openAccount).
    @Published var requestedAccountId: Int?
    /// Bumped to make the tab roots reload after a sign-in / data change.
    @Published var dataVersion = 0

    private var toastTask: Task<Void, Never>?

    init() {
        isSignedIn = SessionStore.shared.hasSession
        NotificationCenter.default.addObserver(forName: .sessionExpired, object: nil, queue: .main) { [weak self] _ in
            self?.signOutLocally(message: "Your session expired. Please sign in again.")
        }
    }

    // MARK: Navigation

    func binding(for tab: Tab) -> Binding<[Route]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    /// Pushes a sub-screen on the current tab (back returns here).
    func open(_ route: Route) {
        var path = paths[tab] ?? []
        path.append(route)
        paths[tab] = path
    }

    func pop() {
        guard var path = paths[tab], !path.isEmpty else { return }
        path.removeLast()
        paths[tab] = path
    }

    /// Switches tab and returns to its root.
    func openTab(_ target: Tab) {
        paths[target] = []
        tab = target
    }

    /// Opens an app screen: tab root first, then the screen (so back returns to the hub); nil-tab screens stack on top.
    func go(_ route: Route) {
        if let target = route.tab {
            paths[target] = []
            tab = target
            // Let the tab switch settle before pushing, as TabView + NavigationStack need a runloop turn.
            DispatchQueue.main.async { self.open(route) }
        } else {
            open(route)
        }
    }

    /// Accounts tab with `accountId` selected.
    func openAccount(_ accountId: Int) {
        requestedAccountId = accountId
        openTab(.accounts)
    }

    /// Opens the screen for a notification `link`; false when it has no app equivalent.
    @discardableResult
    func openLink(_ link: String?) -> Bool {
        guard let destination = NotificationLinks.destination(for: link) else { return false }
        switch destination {
        case .tab(let target): openTab(target)
        case .route(let route): go(route)
        }
        return true
    }

    // MARK: Toast

    func showToast(_ text: String) {
        let message = ToastMessage(text: text)
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            await MainActor.run {
                if self?.toast == message { self?.toast = nil }
            }
        }
    }

    /// Shows an API error unless it is a session error (handled globally).
    func report(_ error: BankError) {
        if !error.isSessionExpired { showToast(error.message) }
    }

    // MARK: Session

    func signedIn() {
        paths = [:]
        tab = .home
        unreadCount = 0
        isSignedIn = true
        dataVersion += 1
        Task {
            await MoneyFormat.shared.refresh(force: true)
            await refreshBadge()
        }
    }

    func signOut() {
        signOutLocally(message: nil)
    }

    private func signOutLocally(message: String?) {
        SessionStore.shared.clear()
        MoneyFormat.shared.reset()
        paths = [:]
        tab = .home
        unreadCount = 0
        showProfileMenu = false
        isSignedIn = false
        if let message = message { showToast(message) }
    }

    func refreshBadge() async {
        guard SessionStore.shared.hasSession else { return }
        if case .success(let count) = await Bank.unreadNotificationCount() {
            await MainActor.run { unreadCount = count.unread ?? 0 }
        }
    }
}

// MARK: - Notification links

enum LinkDestination {
    case tab(Tab)
    case route(Route)
}

/// Maps the web `link` of a notification (e.g. "/billpay", "/account/checking-view") to an app destination.
enum NotificationLinks {

    static func destination(for link: String?) -> LinkDestination? {
        var path = link?.trimmingCharacters(in: .whitespaces) ?? ""
        if path.isEmpty { return nil }
        if let hash = path.firstIndex(of: "#") { path = String(path[..<hash]) }
        if let query = path.firstIndex(of: "?") { path = String(path[..<query]) }
        if let scheme = path.range(of: "://") {
            let afterHost = String(path[scheme.upperBound...])
            if let slash = afterHost.firstIndex(of: "/") {
                path = String(afterHost[slash...])
            } else {
                path = ""
            }
        }
        var segments = path.lowercased().split(separator: "/").map(String.init).filter { !$0.isEmpty }
        if segments.first == "bank" { segments.removeFirst() }
        guard let first = segments.first else { return .tab(.home) }
        switch first {
        case "home", "index", "dashboard": return .tab(.home)
        case "account", "accounts", "checking", "savings": return .tab(.accounts)
        case "billpay", "bill-pay", "bills": return .route(.billPay)
        case "p2p", "payments", "send-money", "zelle": return .route(.sendMoneyHistory)
        case "goals": return .route(.goals)
        case "budgets", "insights": return .route(.budgets)
        case "recurring", "subscriptions": return .route(.recurring)
        case "statements": return .route(.statements)
        case "disputes": return .route(.disputes(transactionId: nil))
        case "loans", "loan": return .route(.loans)
        case "cards", "card": return .route(.cards)
        case "notifications": return .route(.notifications)
        case "atm", "atms": return .tab(.atms)
        case "settings", "user": return .route(.settings)
        default: return nil
        }
    }
}
