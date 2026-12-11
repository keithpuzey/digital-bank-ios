//
//  SendMoneyView.swift
//  Digital Bank
//
//  Send Money (P2P): limits, form -> review -> send, and payment history.
//

import SwiftUI

struct SendMoneyView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    let startOnHistory: Bool

    private enum Mode: Hashable { case send, history }
    private enum Step { case form, review, done }

    @State private var mode: Mode = .send
    @State private var step: Step = .form
    @State private var limits: LoadState<P2pLimits> = .loading
    @State private var fromAccountId: Int?
    @State private var recipient = ""
    @State private var amountText = ""
    @State private var memo = ""
    @State private var showErrors = false
    @State private var preview: P2pPreview?
    @State private var sendError: String?
    @State private var busy = false
    @State private var result: P2pPayment?
    @State private var history: LoadState<[P2pPayment]> = .loading
    @State private var keys = IdempotencyKeys()
    @State private var didInit = false

    var body: some View {
        ScreenScroll(refresh: { await refreshAll() }) {
            DBSegmented(options: [PickerOption(value: Mode.send, title: "Send"), PickerOption(value: Mode.history, title: "History")],
                        selection: $mode, idPrefix: "send_money_tab")
                .padding(.bottom, 14)

            if mode == .send {
                sendSection
            } else {
                historySection
            }
        }
        .shellBar("Send Money")
        .task {
            if !didInit {
                didInit = true
                if startOnHistory { mode = .history }
            }
            await refreshAll()
        }
    }

    // MARK: Send

    @ViewBuilder
    private var sendSection: some View {
        StateView(state: limits, empty: EmptySpec(title: "No eligible accounts", text: nil, icon: DBIcon.accounts),
                  onRetry: { Task { await loadLimits() } }) { info in
            switch step {
            case .form: form(info)
            case .review: review(info)
            case .done: done()
            }
        }
    }

    private func form(_ info: P2pLimits) -> some View {
        let funding = info.fundingAccounts ?? []
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                StatTile(label: "Per payment", value: money.format(info.perPayment), icon: DBIcon.send, id: "limit_per_payment")
                StatTile(label: "Daily limit", value: money.format(info.dailyLimit), icon: DBIcon.chart, tone: .info, id: "limit_daily")
                StatTile(label: "Left today", value: money.format(info.remainingToday), icon: DBIcon.check, tone: .success, id: "limit_remaining")
            }

            VStack(alignment: .leading, spacing: 14) {
                DBPicker(label: "From account",
                         options: funding.compactMap { a in a.id.map { PickerOption(value: $0, title: "\(a.name ?? "") \(TransactionVisuals.shortMask(a.accountNumber)) · \(money.format(a.balance))") } },
                         selection: $fromAccountId, placeholder: "Select account",
                         error: showErrors && fromAccountId == nil ? "Required" : nil, id: "send_from_account")
                DBTextField(label: "Recipient email", text: $recipient, placeholder: "name@example.com",
                            error: showErrors ? recipientError : nil, helper: "Another Digital Bank customer",
                            keyboard: .emailAddress, capitalization: .never, id: "send_recipient")
                DBTextField(label: "Amount", text: $amountText, placeholder: "0.00", prefix: money.current.symbol,
                            error: showErrors ? amountError(info) : nil, keyboard: .decimalPad, id: "send_amount")
                DBTextField(label: "Memo (optional)", text: $memo, placeholder: "What's it for?",
                            error: showErrors ? PayValidation.memoError(memo) : nil, id: "send_memo")
            }
            .dbCard(padding: 16)

            Button("Review") { goToReview(info) }
                .buttonStyle(.dbPrimary)
                .disabled(busy)
                .accessibilityIdentifier("send_review")
        }
    }

    private var recipientError: String? {
        let t = recipient.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return "Required" }
        return PayValidation.isEmail(t) ? nil : "Enter a valid email address"
    }

    private func amountError(_ info: P2pLimits) -> String? {
        if let e = money.validateInput(amountText) { return e }
        return nil
    }

    private func request() -> P2pRequest? {
        guard let from = fromAccountId, let amount = money.parseInput(amountText) else { return nil }
        return P2pRequest(fromAccountId: from, recipient: recipient.trimmingCharacters(in: .whitespaces),
                          amount: amount, memo: PayValidation.memoOrNil(memo))
    }

    private func goToReview(_ info: P2pLimits) {
        showErrors = true
        guard fromAccountId != nil, recipientError == nil, amountError(info) == nil,
              PayValidation.memoError(memo) == nil, let req = request() else { return }
        hideKeyboard()
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.p2pPreview(req) {
            case .success(let p):
                preview = p
                sendError = nil
                step = .review
            case .failure(let error):
                app.report(error)
            }
        }
    }

    private func review(_ info: P2pLimits) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Review payment").dbTitle()
            VStack(spacing: 0) {
                reviewRow("From", preview?.fromAccount?.name ?? "")
                RowDivider().padding(.leading, 14)
                reviewRow("To", reviewRecipient())
                RowDivider().padding(.leading, 14)
                reviewRow("Amount", money.format(preview?.amount))
                if let memo = preview?.memo, !memo.isEmpty {
                    RowDivider().padding(.leading, 14)
                    reviewRow("Memo", memo)
                }
                RowDivider().padding(.leading, 14)
                reviewRow("Left today after this payment", money.format(preview?.remainingTodayAfter))
            }
            .dbCard()

            if let sendError = sendError {
                Text(sendError).font(.system(size: 13)).foregroundColor(DB.error)
                    .accessibilityIdentifier("send_error")
            }

            Button {
                send()
            } label: {
                if busy { ProgressView().tint(DB.onPrimary) } else { Text(sendError == nil ? "Send now" : "Try again") }
            }
            .buttonStyle(.dbPrimary)
            .disabled(busy)
            .accessibilityIdentifier("send_confirm")

            Button("Edit") { step = .form; sendError = nil }
                .buttonStyle(.dbSecondary)
                .disabled(busy)
                .accessibilityIdentifier("send_edit")
        }
    }

    private func reviewRecipient() -> String {
        let name = preview?.recipientName ?? ""
        let email = recipient.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? email : "\(name) (\(email))"
    }

    private func reviewRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).dbCaption()
            Spacer(minLength: 16)
            Text(value).dbBody().fontWeight(.semibold).multilineTextAlignment(.trailing)
        }
        .padding(14)
    }

    private func send() {
        guard let req = request() else { return }
        let fingerprint = "\(req.fromAccountId)|\(req.recipient)|\(req.amount)|\(req.memo ?? "")"
        let key = keys.key(for: fingerprint)
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.p2pSend(req, key: key) {
            case .success(let payment):
                result = payment
                step = .done
                keys.reset()
                app.dataVersion += 1
                await loadHistory()
                await loadLimits(keepStep: true)
            case .failure(let error):
                if !error.isSessionExpired { sendError = error.message }
            }
        }
    }

    private func done() -> some View {
        VStack(spacing: 14) {
            SuccessCard(title: "Money sent to \(result?.counterpartyName ?? recipient)",
                        detail: result?.reference.map { "Reference \($0)" })
            Button("Send another") {
                recipient = ""; amountText = ""; memo = ""; showErrors = false; step = .form; result = nil
            }
            .buttonStyle(.dbPrimary)
            .accessibilityIdentifier("send_another")
            Button("View history") { mode = .history }
                .buttonStyle(.dbSecondary)
                .accessibilityIdentifier("send_view_history")
        }
    }

    // MARK: History

    @ViewBuilder
    private var historySection: some View {
        StateView(state: history,
                  empty: EmptySpec(title: "No payments yet", text: "Money you send or receive shows up here.", icon: DBIcon.send),
                  onRetry: { Task { await loadHistory() } }) { items in
            RowsCard {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    if index > 0 { RowDivider() }
                    let sent = (item.direction ?? "").uppercased() == "SENT"
                    ListRow(title: item.counterpartyName ?? "Digital Bank customer",
                            subtitle: [sent ? "Sent" : "Received", Dates.formatShortDate(item.createdDate), item.memo]
                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                            icon: sent ? DBIcon.up : DBIcon.down,
                            tone: sent ? .neutral : .success,
                            amountUsd: item.amount.map { sent ? -abs($0) : abs($0) },
                            meta: item.reference)
                }
            }
            .accessibilityIdentifier("send_history_list")
        }
    }

    // MARK: Loading

    private func refreshAll() async {
        await money.refresh()
        await loadLimits(keepStep: step != .form)
        await loadHistory()
    }

    private func loadLimits(keepStep: Bool = false) async {
        switch await Bank.p2pLimits() {
        case .success(let info):
            limits = .content(info)
            if fromAccountId == nil || !(info.fundingAccounts ?? []).contains(where: { $0.id == fromAccountId }) {
                fromAccountId = info.fundingAccounts?.first?.id
            }
        case .failure(let error):
            if limits.content == nil && !error.isSessionExpired { limits = .error(error.message) } else { app.report(error) }
        }
    }

    private func loadHistory() async {
        switch await Bank.p2pHistory() {
        case .success(let list): history = list.isEmpty ? .empty : .content(list)
        case .failure(let error):
            if history.content == nil && !error.isSessionExpired { history = .error(error.message) } else { app.report(error) }
        }
    }
}
