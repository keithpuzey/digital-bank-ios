//
//  StatementsView.swift
//  Digital Bank
//
//  Account statements by month or custom date range, with CSV download / share.
//

import SwiftUI
import UIKit

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct StatementsView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    private enum Mode: Hashable { case month, range }

    @State private var accounts: LoadState<[Account]> = .loading
    @State private var months: [String] = []
    @State private var accountId: Int?
    @State private var mode: Mode = .month
    @State private var month: String?
    @State private var from = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var to = Date()
    @State private var showErrors = false
    @State private var busy = false
    @State private var statement: Statement?
    @State private var shareURL: URL?
    @State private var showShare = false

    var body: some View {
        ScreenScroll(refresh: { await load() }) {
            StateView(state: accounts, empty: EmptySpec(title: "You don’t have any accounts yet.", text: nil, icon: DBIcon.accounts),
                      onRetry: { Task { await load() } }) { list in
                VStack(alignment: .leading, spacing: 14) {
                    form(list)
                    if let statement = statement { result(statement) }
                }
            }
        }
        .shellBar("Statements")
        .task { await load() }
        .sheet(isPresented: $showShare) {
            if let url = shareURL { ShareSheet(items: [url]) }
        }
    }

    private func form(_ list: [Account]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            DBPicker(label: "Account",
                     options: list.compactMap { a in a.id.map { PickerOption(value: $0, title: "\(a.name ?? "") \(TransactionVisuals.shortMask(a.accountNumber))") } },
                     selection: $accountId, placeholder: "Select account",
                     error: showErrors && accountId == nil ? "Please choose an account" : nil, id: "statement_account")
            DBSegmented(options: [PickerOption(value: Mode.month, title: "Month"), PickerOption(value: Mode.range, title: "Custom dates")],
                        selection: $mode, idPrefix: "statement_mode")
            if mode == .month {
                DBPicker(label: "Statement month",
                         options: months.map { PickerOption(value: $0, title: Dates.formatMonth($0, long: true)) },
                         selection: $month, placeholder: "Select month",
                         error: showErrors && month == nil ? "Please choose a month" : nil, id: "statement_month")
            } else {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("From").font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                        DatePicker("From", selection: $from, in: ...Date(), displayedComponents: .date)
                            .labelsHidden().accessibilityIdentifier("statement_from")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("To").font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                        DatePicker("To", selection: $to, in: ...Date(), displayedComponents: .date)
                            .labelsHidden().accessibilityIdentifier("statement_to")
                    }
                    Spacer()
                }
                if showErrors, let e = rangeError {
                    Text(e).font(.system(size: 12)).foregroundColor(DB.error)
                }
            }
            Button {
                view()
            } label: {
                if busy { ProgressView().tint(DB.onPrimary) } else { Text("View statement") }
            }
            .buttonStyle(.dbPrimary)
            .disabled(busy)
            .accessibilityIdentifier("statement_view")
        }
        .padding(16)
        .dbCard()
    }

    private var rangeError: String? {
        let cal = Calendar.current
        let a = cal.startOfDay(for: from), b = cal.startOfDay(for: to)
        if a > b { return "The start date must be on or before the end date" }
        let days = cal.dateComponents([.day], from: a, to: b).day ?? 0
        return days + 1 > 366 ? "A statement can cover at most 366 days" : nil
    }

    private func result(_ s: Statement) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s.accountName ?? "").dbTitle()
                Text([s.maskedAccountNumber, s.periodLabel].compactMap { $0 }.joined(separator: " · ")).dbCaption()
            }
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    StatTile(label: "Opening balance", value: money.format(s.openingBalance), icon: DBIcon.statement, id: "statement_opening")
                    StatTile(label: "Closing balance", value: money.format(s.closingBalance), icon: DBIcon.statement, tone: .info, id: "statement_closing")
                }
                HStack(spacing: 8) {
                    StatTile(label: "Credits", value: money.format(s.totalCredits), icon: DBIcon.down, tone: .success,
                             sub: "\(s.creditCount ?? 0) transactions", id: "statement_credits")
                    StatTile(label: "Debits", value: money.format(s.totalDebits), icon: DBIcon.up, tone: .warning,
                             sub: "\(s.debitCount ?? 0) transactions", id: "statement_debits")
                }
            }
            HStack(spacing: 8) {
                Button { exportCsv() } label: { Label("Download CSV", systemImage: "arrow.down.doc") }
                    .buttonStyle(.dbTonal).accessibilityIdentifier("statement_download")
                Button { exportCsv() } label: { Label("Share", systemImage: "square.and.arrow.up") }
                    .buttonStyle(.dbSecondary).accessibilityIdentifier("statement_share")
            }
            SectionHeader(title: "Transactions")
            let lines = s.transactions ?? []
            if lines.isEmpty {
                Text("No transactions in this period.").dbCaption()
            } else {
                RowsCard {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        if index > 0 { RowDivider() }
                        ListRow(title: line.description,
                                subtitle: [Dates.formatShortDate(line.date), line.category].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                                icon: TransactionVisuals.transactionIcon(amount: line.amount),
                                tone: TransactionVisuals.transactionTone(line.amount),
                                amountUsd: line.amount,
                                meta: line.balance.map { "Bal " + money.format($0) })
                    }
                }
            }
        }
    }

    // MARK: Actions

    private func periodParams() -> (month: String?, from: String?, to: String?)? {
        showErrors = true
        guard accountId != nil else { return nil }
        if mode == .month {
            guard let m = month else { return nil }
            return (m, nil, nil)
        }
        guard rangeError == nil else { return nil }
        return (nil, Dates.toApi(from), Dates.toApi(to))
    }

    private func view() {
        guard let id = accountId, let p = periodParams() else { return }
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.statement(accountId: id, month: p.month, from: p.from, to: p.to) {
            case .success(let s): statement = s
            case .failure(let error): app.report(error)
            }
        }
    }

    private func exportCsv() {
        guard let id = accountId, let p = periodParams() else { return }
        Task {
            switch await Bank.statementCsv(accountId: id, month: p.month, from: p.from, to: p.to) {
            case .success(let data):
                let mask = (statement?.maskedAccountNumber ?? "account").filter { $0.isLetter || $0.isNumber }
                let period = p.month ?? "\(p.from ?? "")_\(p.to ?? "")"
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("statement-\(mask)-\(period).csv")
                do {
                    try data.write(to: url, options: .atomic)
                    shareURL = url
                    showShare = true
                } catch {
                    app.showToast("Couldn’t save the file")
                }
            case .failure(let error): app.report(error)
            }
        }
    }

    private func load() async {
        await money.refresh()
        if case .success(let list) = await Bank.statementMonths() {
            months = list
            if month == nil { month = list.first }
        }
        switch await Bank.meSummary() {
        case .success(let me):
            let list = me.accounts ?? []
            accounts = list.isEmpty ? .empty : .content(list)
            if accountId == nil { accountId = list.first?.id }
        case .failure(let error):
            if accounts.content == nil && !error.isSessionExpired { accounts = .error(error.message) } else { app.report(error) }
        }
    }
}
