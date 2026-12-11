//
//  TransferView.swift
//  Digital Bank
//
//  Transfer between the user's own accounts.
//

import SwiftUI

struct TransferBetweenAccountsView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    @State private var accounts: LoadState<[Account]> = .loading
    @State private var fromId: Int?
    @State private var toId: Int?
    @State private var amountText = ""
    @State private var showErrors = false
    @State private var busy = false
    @State private var completed: [Account]?
    @State private var keys = IdempotencyKeys()

    var body: some View {
        ScreenScroll(refresh: { await load() }) {
            StateView(state: accounts,
                      empty: EmptySpec(title: "No accounts to transfer between", text: "Open a checking or savings account to move money.", icon: DBIcon.swap),
                      onRetry: { Task { await load() } }) { list in
                if let done = completed {
                    successView(done)
                } else if list.count < 2 {
                    EmptyStateView(spec: EmptySpec(title: "You need at least two accounts to transfer", text: nil, icon: DBIcon.swap))
                } else {
                    form(list)
                }
            }
        }
        .shellBar("Transfer")
        .task { await load() }
    }

    private func form(_ list: [Account]) -> some View {
        let options = list.compactMap { a in a.id.map { PickerOption(value: $0, title: "\(a.name ?? "") \(TransactionVisuals.shortMask(a.accountNumber)) · \(money.format(a.balance))") } }
        return VStack(alignment: .leading, spacing: 14) {
            Text("Move money between your checking and savings accounts.").dbCaption()
            VStack(spacing: 14) {
                DBPicker(label: "From account", options: options, selection: $fromId, placeholder: "Select account",
                         error: showErrors && fromId == nil ? "Required" : nil, id: "transfer_from")
                HStack {
                    Spacer()
                    Button {
                        let f = fromId
                        fromId = toId
                        toId = f
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(DB.primary)
                            .frame(width: 40, height: 40)
                            .background(DB.primaryContainer)
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Swap from and to accounts")
                    .accessibilityIdentifier("transfer_swap")
                    Spacer()
                }
                DBPicker(label: "To account", options: options, selection: $toId, placeholder: "Select account",
                         error: showErrors ? toError : nil, id: "transfer_to")
                DBTextField(label: "Amount", text: $amountText, placeholder: "0.00", prefix: money.current.symbol,
                            error: showErrors ? money.validateInput(amountText) : nil, keyboard: .decimalPad, id: "transfer_amount")
            }
            .dbCard(padding: 16)

            Button {
                submit(list)
            } label: {
                if busy { ProgressView().tint(DB.onPrimary) } else { Text("Transfer") }
            }
            .buttonStyle(.dbPrimary)
            .disabled(busy)
            .accessibilityIdentifier("transfer_submit")
        }
    }

    private var toError: String? {
        if toId == nil { return "Required" }
        if toId == fromId { return "Choose a different account" }
        return nil
    }

    private func submit(_ list: [Account]) {
        showErrors = true
        guard let from = fromId, let to = toId, toError == nil, money.validateInput(amountText) == nil,
              let amount = money.parseInput(amountText) else { return }
        hideKeyboard()
        let key = keys.key(for: "\(from)|\(to)|\(amount)")
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.transfer(fromAccountId: from, toAccountId: to, amount: amount, key: key) {
            case .success:
                keys.reset()
                app.dataVersion += 1
                if case .success(let summary) = await Bank.meSummary() {
                    let fresh = summary.accounts ?? []
                    accounts = .content(fresh)
                    completed = fresh.filter { $0.id == from || $0.id == to }
                } else {
                    completed = list.filter { $0.id == from || $0.id == to }
                }
            case .failure(let error):
                app.report(error)
            }
        }
    }

    private func successView(_ updated: [Account]) -> some View {
        VStack(spacing: 14) {
            SuccessCard(title: "Transfer complete")
            VStack(alignment: .leading, spacing: 0) {
                Text("New balances").dbTitle().padding(14)
                ForEach(updated) { account in
                    RowDivider().padding(.leading, 0)
                    HStack {
                        Text(account.name ?? "").dbBody()
                        Spacer()
                        Text(money.format(account.balance)).dbAmount().foregroundColor(DB.onSurface)
                    }
                    .padding(14)
                }
            }
            .dbCard()
            Button("Make another transfer") {
                completed = nil; amountText = ""; showErrors = false
            }
            .buttonStyle(.dbPrimary)
            .accessibilityIdentifier("transfer_another")
            Button("View accounts") { app.openTab(.accounts) }
                .buttonStyle(.dbSecondary)
                .accessibilityIdentifier("transfer_view_accounts")
        }
    }

    private func load() async {
        await money.refresh()
        switch await Bank.meSummary() {
        case .success(let summary):
            let list = (summary.accounts ?? []).filter { $0.category?.uppercased() != "LON" }
            accounts = list.isEmpty ? .empty : .content(list)
            if fromId == nil { fromId = list.first?.id }
            if toId == nil { toId = list.first(where: { $0.id != fromId })?.id }
        case .failure(let error):
            if accounts.content == nil && !error.isSessionExpired { accounts = .error(error.message) } else { app.report(error) }
        }
    }
}
