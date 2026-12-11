//
//  AccountsView.swift
//  Digital Bank
//
//  Accounts tab: account selector, balance header and the account's transactions.
//

import SwiftUI

struct AccountsView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    @State private var accounts: LoadState<[UserAccount]> = .loading
    @State private var selectedId: Int?
    @State private var transactions: LoadState<[AccountTransaction]> = .loading
    @State private var profile: UserProfile?

    var body: some View {
        ScreenScroll(refresh: { await loadAccounts() }) {
            StateView(state: accounts, empty: EmptySpec(title: "No accounts yet", text: "Your accounts will appear here.", icon: DBIcon.accounts),
                      onRetry: { Task { await loadAccounts() } }) { list in
                content(list)
            }
        }
        .shellBar("Accounts")
        .task { await loadAccounts() }
        .onChange(of: app.dataVersion) { _ in Task { await loadAccounts() } }
        .onChange(of: app.requestedAccountId) { newValue in
            if let id = newValue { select(id) }
        }
    }

    @ViewBuilder
    private func content(_ list: [UserAccount]) -> some View {
        let selected = list.first(where: { $0.id == selectedId }) ?? list.first

        DBPicker(label: "Account",
                 options: list.compactMap { account in
                     account.id.map { PickerOption(value: $0, title: "\(account.name ?? "") \(TransactionVisuals.shortMask(account.accountNumber))") }
                 },
                 selection: Binding(get: { selected?.id }, set: { if let id = $0 { select(id) } }),
                 id: "accountSpinner")

        if let account = selected {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    IconBubble(systemName: TransactionVisuals.accountIcon(account.accountType?.category),
                               tone: TransactionVisuals.accountTone(account.accountType?.category), size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(account.name ?? "").dbTitle().accessibilityIdentifier("accountName")
                        Text(TransactionVisuals.maskAccountNumber(account.accountNumber)).dbCaption()
                            .accessibilityIdentifier("accountNumber")
                    }
                    Spacer()
                }
                Text("Available balance").dbCaption().padding(.top, 8)
                Text(money.format(account.currentBalance))
                    .font(.system(size: 28, weight: .bold)).monospacedDigit().foregroundColor(DB.onSurface)
                    .accessibilityIdentifier("accountBalance")
                if let profile = profile {
                    Text([profile.firstName, profile.lastName].compactMap { $0 }.joined(separator: " "))
                        .dbBody().padding(.top, 6).accessibilityIdentifier("accountHolderName")
                    Text(profile.emailAddress ?? "").dbCaption().accessibilityIdentifier("accountEmail")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .dbCard(padding: 16)
            .padding(.top, 12)

            SectionHeader(title: "Transactions")
            StateView(state: transactions,
                      empty: EmptySpec(title: "No transactions", text: "Transactions on this account will show up here.", icon: DBIcon.receipt),
                      onRetry: { Task { await loadTransactions() } }) { items in
                RowsCard {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, tx in
                        if index > 0 { RowDivider() }
                        ListRow(title: tx.description,
                                subtitle: Dates.formatShortDate(tx.transactionDate),
                                icon: TransactionVisuals.transactionIcon(amount: tx.amount),
                                tone: TransactionVisuals.transactionTone(tx.amount),
                                amountUsd: tx.amount,
                                meta: tx.runningBalance.map { "Bal " + money.format($0) })
                    }
                }
                .accessibilityIdentifier("transactionsList")
            }
        }
    }

    private func select(_ id: Int) {
        guard selectedId != id else { return }
        selectedId = id
        app.requestedAccountId = nil
        transactions = .loading
        Task { await loadTransactions() }
    }

    private func loadAccounts() async {
        await money.refresh()
        if profile == nil, case .success(let p) = await Bank.profile() { profile = p }
        switch await Bank.userAccounts() {
        case .success(let list):
            if list.isEmpty { accounts = .empty; return }
            accounts = .content(list)
            let wanted = app.requestedAccountId ?? selectedId
            selectedId = list.first(where: { $0.id == wanted })?.id ?? list.first?.id
            app.requestedAccountId = nil
            await loadTransactions()
        case .failure(let error):
            if accounts.content != nil { app.report(error) } else if !error.isSessionExpired { accounts = .error(error.message) }
        }
    }

    private func loadTransactions() async {
        guard let id = selectedId else { return }
        switch await Bank.accountTransactions(accountId: id) {
        case .success(let list):
            guard id == selectedId else { return }
            transactions = list.isEmpty ? .empty : .content(list)
        case .failure(let error):
            if !error.isSessionExpired { transactions = .error(error.message) }
        }
    }
}
