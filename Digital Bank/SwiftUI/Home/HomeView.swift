//
//  HomeView.swift
//  Digital Bank
//
//  Home tab: navy hero with total balance + quick actions, account cards, recent activity.
//

import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    @State private var state: LoadState<MeSummary> = .loading

    var body: some View {
        ScreenScroll(refresh: { await load() }) {
            StateView(state: state, empty: EmptySpec(title: "No accounts yet", text: "Your accounts will appear here.", icon: DBIcon.accounts),
                      onRetry: { Task { await load() } }) { summary in
                content(summary)
            }
            DemoDisclaimer()
        }
        .shellBar("Home")
        .task { await load() }
        .onChange(of: app.dataVersion) { _ in Task { await load() } }
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ summary: MeSummary) -> some View {
        hero(summary)

        SectionHeader(title: "Your accounts")
        VStack(spacing: 10) {
            ForEach(summary.accounts ?? []) { account in
                AccountCard(account: account) {
                    if let id = account.id { app.openAccount(id) }
                }
            }
        }
        if (summary.accounts ?? []).isEmpty {
            EmptyStateView(spec: EmptySpec(title: "No accounts yet", text: nil, icon: DBIcon.accounts))
        }

        SectionHeader(title: "Recent activity", action: "See all", actionId: "home_see_all") {
            if let first = summary.accounts?.first?.id { app.openAccount(first) } else { app.openTab(.accounts) }
        }
        let recent = Array((summary.recentTransactions ?? []).prefix(5))
        if recent.isEmpty {
            EmptyStateView(spec: EmptySpec(title: "No recent activity", text: "New transactions will show up here.", icon: DBIcon.receipt))
        } else {
            RowsCard {
                ForEach(Array(recent.enumerated()), id: \.offset) { index, tx in
                    if index > 0 { RowDivider() }
                    ListRow(title: tx.description,
                            subtitle: [tx.accountName, Dates.formatShortDate(tx.transactionDate)]
                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                            icon: TransactionVisuals.transactionIcon(amount: tx.amount, typeCode: tx.typeCode),
                            tone: TransactionVisuals.transactionTone(tx.amount),
                            amountUsd: tx.amount)
                }
            }
            .accessibilityIdentifier("home_recent_activity")
        }
    }

    private func hero(_ summary: MeSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(greeting()), \(summary.firstName ?? "")")
                .font(.system(size: 14))
                .foregroundColor(DB.heroTextMuted)
                .accessibilityIdentifier("home_greeting")
            Text("Total balance")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(DB.heroTextMuted)
                .padding(.top, 8)
            Text(money.format(summary.totalBalance))
                .font(.system(size: 34, weight: .bold))
                .monospacedDigit()
                .foregroundColor(DB.heroText)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .accessibilityIdentifier("home_total_balance")
            Text("Checking + savings · \(money.current.code)")
                .font(.system(size: 12))
                .foregroundColor(DB.heroTextMuted)

            HStack(spacing: 8) {
                heroAction("Send", icon: DBIcon.send, id: "home_action_send") { app.go(.sendMoney) }
                heroAction("Pay bill", icon: DBIcon.receipt, id: "home_action_bill") { app.go(.billPay) }
                heroAction("Transfer", icon: DBIcon.swap, id: "home_action_transfer") { app.go(.transfer) }
                heroAction("Goals", icon: DBIcon.flag, id: "home_action_goals") { app.go(.goals) }
            }
            .padding(.top, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(
            LinearGradient(colors: [DB.navy, DB.navy2], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func heroAction(_ title: String, icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Circle())
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(DB.heroText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func greeting() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 { return "Good morning" }
        if hour < 18 { return "Good afternoon" }
        return "Good evening"
    }

    // MARK: Loading

    private func load() async {
        await money.refresh()
        switch await Bank.meSummary() {
        case .success(let summary):
            money.select(summary.displayCurrency)
            state = .content(summary)
            if let unread = summary.unreadNotifications { app.unreadCount = unread }
        case .failure(let error):
            if state.content != nil {
                app.report(error)
            } else if !error.isSessionExpired {
                state = .error(error.message)
            }
        }
    }
}
