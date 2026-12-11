//
//  DisputesView.swift
//  Digital Bank
//
//  Transaction disputes: list, withdraw, and the "Dispute a transaction" form.
//

import SwiftUI

struct DisputesView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    let preselectTransactionId: Int?

    @State private var disputes: LoadState<[Dispute]> = .loading
    @State private var showForm = false
    @State private var withdrawTarget: Dispute?
    @State private var didPreselect = false

    var body: some View {
        ScreenScroll(refresh: { await load() }) {
            Text("Don't recognize a charge, or were charged twice? Dispute a debit from the last 120 days.")
                .dbCaption().padding(.bottom, 12)
            Button("Dispute a transaction") { showForm = true }
                .buttonStyle(.dbPrimary)
                .accessibilityIdentifier("disputes_new")
                .padding(.bottom, 12)
            StateView(state: disputes,
                      empty: EmptySpec(title: "No disputes", text: "Transactions you dispute appear here while we review them.", icon: DBIcon.warning),
                      onRetry: { Task { await load() } }) { list in
                VStack(spacing: 10) {
                    ForEach(list) { dispute in card(dispute) }
                }
            }
        }
        .shellBar("Disputes")
        .task {
            await load()
            if !didPreselect, preselectTransactionId != nil {
                didPreselect = true
                showForm = true
            }
        }
        .sheet(isPresented: $showForm) {
            DisputeFormSheet(preselectTransactionId: preselectTransactionId) { description in
                app.showToast("Dispute submitted for \(description). We'll review it and notify you of the outcome.")
                Task { await load(); await app.refreshBadge() }
            }
            .presentationDetents([.large])
        }
        .alert("Withdraw this dispute?", isPresented: Binding(get: { withdrawTarget != nil }, set: { if !$0 { withdrawTarget = nil } })) {
            Button("Withdraw", role: .destructive) { if let d = withdrawTarget { withdraw(d) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("We'll stop reviewing the charge for \(money.format(withdrawTarget?.amount)) (\(withdrawTarget?.transactionDescription ?? "")). You can't dispute this transaction again.")
        }
    }

    private func card(_ dispute: Dispute) -> some View {
        let status = (dispute.status ?? "").uppercased()
        let underReview = status == "UNDER_REVIEW" || status == "PENDING" || status == "OPEN"
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                IconBubble(systemName: DBIcon.warning, tone: Tone.of(status))
                VStack(alignment: .leading, spacing: 2) {
                    Text(dispute.transactionDescription ?? "").dbBody().fontWeight(.semibold)
                    Text([dispute.accountName, Dates.formatShortDate(dispute.transactionDate)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).dbCaption()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(money.format(dispute.amount.map { abs($0) })).dbAmount().foregroundColor(DB.onSurface)
                    Pill(text: dispute.statusLabel ?? (underReview ? "Under review" : (dispute.status ?? "")), tone: Tone.of(status))
                }
            }
            if let reason = dispute.reasonLabel ?? dispute.reason { Text("Reason: \(reason)").dbCaption() }
            if let note = dispute.resolutionNote, !note.isEmpty { Text("Resolution: \(note)").dbCaption() }
            if let refund = dispute.refundTransactionNumber { Text("Refund transaction \(refund)").dbCaption() }
            if let opened = dispute.createdDate { Text("Opened \(Dates.formatDate(opened))").dbCaption() }
            if underReview {
                Button("Withdraw dispute") { withdrawTarget = dispute }
                    .buttonStyle(.dbText)
                    .accessibilityIdentifier("dispute_withdraw_\(dispute.id ?? 0)")
            }
        }
        .padding(14)
        .dbCard()
    }

    private func withdraw(_ dispute: Dispute) {
        guard let id = dispute.id else { return }
        Task {
            switch await Bank.withdrawDispute(id: id) {
            case .success:
                app.showToast("Dispute withdrawn")
                await load()
            case .failure(let error): app.report(error)
            }
        }
    }

    private func load() async {
        await money.refresh()
        switch await Bank.disputes() {
        case .success(let list): disputes = list.isEmpty ? .empty : .content(list)
        case .failure(let error):
            if disputes.content == nil && !error.isSessionExpired { disputes = .error(error.message) } else { app.report(error) }
        }
    }
}

struct DisputeFormSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var money = MoneyFormat.shared

    let preselectTransactionId: Int?
    let onSubmitted: (String) -> Void

    @State private var eligible: LoadState<[TransactionSummary]> = .loading
    @State private var reasons: [(code: String, label: String)] = []
    @State private var transactionId: Int?
    @State private var reason: String?
    @State private var details = ""
    @State private var showErrors = false
    @State private var busy = false
    @State private var notEligible = false

    var body: some View {
        NavigationStack {
            ScreenScroll {
                StateView(state: eligible,
                          empty: EmptySpec(title: "Nothing to dispute",
                                           text: "There are no transactions you can dispute right now. Only debits from the last 120 days that aren't transfers or already disputed are eligible.",
                                           icon: DBIcon.warning)) { list in
                    VStack(spacing: 14) {
                        if notEligible {
                            Text("That transaction can't be disputed. It may already be disputed, be older than 120 days, or not be a debit from your account.")
                                .font(.system(size: 13)).foregroundColor(DB.error)
                        }
                        DBPicker(label: "Transaction",
                                 options: list.compactMap { t in t.id.map { PickerOption(value: $0, title: "\(t.description ?? "") · \(money.format(t.amount.map { abs($0) })) · \(Dates.formatShortDate(t.transactionDate))") } },
                                 selection: $transactionId, placeholder: "Select transaction",
                                 error: showErrors && transactionId == nil ? "Choose a transaction" : nil, id: "dispute_transaction")
                        DBPicker(label: "What happened?",
                                 options: reasons.map { PickerOption(value: $0.code, title: $0.label) },
                                 selection: $reason, placeholder: "Select reason",
                                 error: showErrors && reason == nil ? "Choose a reason" : nil, id: "dispute_reason")
                        DBTextField(label: "Details", text: $details, placeholder: "",
                                    error: showErrors ? detailsError : nil,
                                    helper: reason == "OTHER" ? "Required when the reason is Other." : "Optional – anything that helps us review the charge.",
                                    id: "dispute_details", multiline: true)
                        Button {
                            submit(list)
                        } label: {
                            if busy { ProgressView().tint(DB.onPrimary) } else { Text("Submit dispute") }
                        }
                        .buttonStyle(.dbPrimary)
                        .disabled(busy)
                        .accessibilityIdentifier("dispute_submit")
                    }
                }
            }
            .navigationTitle("Dispute a transaction")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task { await load() }
        }
    }

    private var detailsError: String? {
        let t = details.trimmingCharacters(in: .whitespacesAndNewlines)
        if reason == "OTHER" && t.isEmpty { return "Tell us what happened" }
        return t.count > 500 ? "Details can be at most 500 characters" : nil
    }

    private func submit(_ list: [TransactionSummary]) {
        showErrors = true
        guard let tx = transactionId, let reason = reason, detailsError == nil else { return }
        hideKeyboard()
        let t = details.trimmingCharacters(in: .whitespacesAndNewlines)
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.createDispute(DisputeRequest(transactionId: tx, reason: reason, details: t.isEmpty ? nil : t)) {
            case .success:
                onSubmitted(list.first(where: { $0.id == tx })?.description ?? "the transaction")
                dismiss()
            case .failure(let error):
                if error.httpCode == 409 || error.httpCode == 422 { notEligible = true } else { app.report(error) }
            }
        }
    }

    private func load() async {
        async let reasonResult = Bank.disputeReasons()
        switch await Bank.disputeEligible() {
        case .success(let list):
            eligible = list.isEmpty ? .empty : .content(list)
            if let wanted = preselectTransactionId {
                if list.contains(where: { $0.id == wanted }) { transactionId = wanted } else { notEligible = true }
            }
        case .failure(let error):
            eligible = .error(error.message)
        }
        if case .success(let map) = await reasonResult {
            reasons = map.map { (code: $0.key, label: $0.value) }.sorted { $0.label < $1.label }
        }
    }
}
