//
//  BillPayView.swift
//  Digital Bank
//
//  Bill Pay: Pay a bill, Scheduled, History and Payees tabs, plus the add-payee sheet.
//

import SwiftUI

struct BillPayView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    private enum Tab: Hashable { case pay, scheduled, history, payees }

    @State private var tab: Tab = .pay
    @State private var summary: BillPaySummary?
    @State private var payees: LoadState<[Payee]> = .loading
    @State private var scheduled: LoadState<[ScheduledPayment]> = .loading
    @State private var history: LoadState<[BillPaymentHistory]> = .loading
    @State private var checking: [Account] = []
    @State private var categories: [BudgetCategory] = []

    // Pay form
    @State private var payeeId: Int?
    @State private var fromId: Int?
    @State private var amountText = ""
    @State private var date = Date()
    @State private var frequency: String? = "ONCE"
    @State private var memo = ""
    @State private var showErrors = false
    @State private var busy = false
    @State private var resultText: (title: String, ok: Bool)?
    @State private var keys = IdempotencyKeys()

    @State private var showAddPayee = false
    @State private var cancelTarget: ScheduledPayment?
    @State private var deleteTarget: Payee?

    private let frequencies: [PickerOption<String>] = [
        PickerOption(value: "ONCE", title: "One time"),
        PickerOption(value: "WEEKLY", title: "Weekly"),
        PickerOption(value: "BIWEEKLY", title: "Every 2 weeks"),
        PickerOption(value: "MONTHLY", title: "Monthly")
    ]

    var body: some View {
        ScreenScroll(refresh: { await refreshAll() }) {
            summaryRow
                .padding(.bottom, 12)
            DBSegmented(options: [PickerOption(value: Tab.pay, title: "Pay a bill"),
                                  PickerOption(value: Tab.scheduled, title: "Scheduled"),
                                  PickerOption(value: Tab.history, title: "History"),
                                  PickerOption(value: Tab.payees, title: "Payees")],
                        selection: $tab, idPrefix: "bill_pay_tab")
                .padding(.bottom, 14)
            switch tab {
            case .pay: paySection
            case .scheduled: scheduledSection
            case .history: historySection
            case .payees: payeesSection
            }
        }
        .shellBar("Bill Pay")
        .task { await refreshAll() }
        .sheet(isPresented: $showAddPayee) {
            AddPayeeSheet(categories: categories) { name in
                app.showToast("\(name) added")
                Task { await loadPayees() }
            }
            .presentationDetents([.large])
        }
        .alert("Cancel this payment?", isPresented: Binding(get: { cancelTarget != nil }, set: { if !$0 { cancelTarget = nil } }), presenting: cancelTarget) { item in
            Button("Cancel payment", role: .destructive) { cancel(item) }
            Button("Keep", role: .cancel) {}
        } message: { item in
            Text("The scheduled payment of \(money.format(item.amount)) to \(item.payeeName ?? "") will not be made.")
        }
        .alert("Delete payee?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }), presenting: deleteTarget) { item in
            Button("Delete payee", role: .destructive) { delete(item) }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text("\(item.name ?? "") will be removed from your payees.")
        }
    }

    // MARK: Summary

    private var summaryRow: some View {
        HStack(spacing: 8) {
            StatTile(label: "Scheduled", value: summary?.activeCount.map { "\($0)" } ?? "—", icon: DBIcon.repeatArrows, id: "bill_summary_scheduled")
            StatTile(label: "Due next 30 days", value: summary?.dueNext30Days.map { money.format($0) } ?? "—", icon: DBIcon.warning, tone: .warning, id: "bill_summary_due")
            StatTile(label: "Paid this month", value: summary?.paidThisMonth.map { money.format($0) } ?? "—", icon: DBIcon.check, tone: .success, id: "bill_summary_paid")
        }
    }

    // MARK: Pay

    @ViewBuilder
    private var paySection: some View {
        if let result = resultText {
            VStack(spacing: 14) {
                SuccessCard(title: result.title, icon: result.ok ? DBIcon.check : DBIcon.warning, tone: result.ok ? .success : .danger)
                Button("Pay another bill") { resultText = nil; amountText = ""; memo = ""; showErrors = false }
                    .buttonStyle(.dbPrimary).accessibilityIdentifier("bill_new_payment")
                Button("View scheduled payments") { tab = .scheduled; resultText = nil }
                    .buttonStyle(.dbSecondary).accessibilityIdentifier("bill_view_scheduled")
            }
        } else if case .content(let list) = payees, !list.isEmpty {
            if checking.isEmpty {
                EmptyStateView(spec: EmptySpec(title: "You need a checking account to pay bills", text: nil, icon: DBIcon.accounts))
            } else {
                payForm(list)
            }
        } else if payees.isLoading {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 48)
        } else {
            VStack(spacing: 14) {
                EmptyStateView(spec: EmptySpec(title: "Add a payee first",
                                               text: "Save the company you want to pay, then come back to pay or schedule a bill.",
                                               icon: DBIcon.receipt))
                Button("Add payee") { showAddPayee = true }.buttonStyle(.dbPrimary).accessibilityIdentifier("bill_add_payee_empty")
            }
        }
    }

    private func payForm(_ list: [Payee]) -> some View {
        let isToday = Calendar.current.isDateInToday(date)
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                DBPicker(label: "Payee",
                         options: list.compactMap { p in p.id.map { PickerOption(value: $0, title: p.name ?? "") } },
                         selection: $payeeId, placeholder: "Select payee",
                         error: showErrors && payeeId == nil ? "Required" : nil, id: "bill_payee")
                DBPicker(label: "From account",
                         options: checking.compactMap { a in a.id.map { PickerOption(value: $0, title: "\(a.name ?? "") \(TransactionVisuals.shortMask(a.accountNumber)) · \(money.format(a.balance))") } },
                         selection: $fromId, placeholder: "Select account",
                         error: showErrors && fromId == nil ? "Required" : nil, id: "bill_from")
                DBTextField(label: "Amount", text: $amountText, placeholder: "0.00", prefix: money.current.symbol,
                            error: showErrors ? money.validateInput(amountText) : nil, keyboard: .decimalPad, id: "bill_amount")
                VStack(alignment: .leading, spacing: 6) {
                    Text("Payment date").font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                    DatePicker("Choose payment date", selection: $date, in: Date()..., displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .accessibilityIdentifier("bill_date")
                    if let e = showErrors ? dateError : nil {
                        Text(e).font(.system(size: 12)).foregroundColor(DB.error)
                    }
                }
                DBPicker(label: "Frequency", options: frequencies, selection: $frequency, id: "bill_frequency")
                DBTextField(label: "Memo (optional)", text: $memo, placeholder: "",
                            error: showErrors ? PayValidation.memoError(memo) : nil, id: "bill_memo")
            }
            .dbCard(padding: 16)

            Button {
                submit(today: isToday)
            } label: {
                if busy { ProgressView().tint(DB.onPrimary) } else { Text(isToday && frequency == "ONCE" ? "Pay now" : "Schedule payment") }
            }
            .buttonStyle(.dbPrimary)
            .disabled(busy)
            .accessibilityIdentifier("bill_submit")
        }
    }

    private var dateError: String? {
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 365, to: start) ?? start
        let d = Calendar.current.startOfDay(for: date)
        return (d < start || d > end) ? "Choose a date within the next 365 days" : nil
    }

    private func submit(today: Bool) {
        showErrors = true
        guard let payee = payeeId, let from = fromId, money.validateInput(amountText) == nil,
              let amount = money.parseInput(amountText), dateError == nil, PayValidation.memoError(memo) == nil else { return }
        hideKeyboard()
        let freq = frequency ?? "ONCE"
        let request = ScheduledPaymentRequest(payeeId: payee, fromAccountId: from, amount: amount,
                                              paymentDate: Dates.toApi(date), frequency: freq,
                                              memo: PayValidation.memoOrNil(memo))
        let key = keys.key(for: "\(payee)|\(from)|\(amount)|\(request.paymentDate)|\(freq)|\(memo)")
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.schedulePayment(request, key: key) {
            case .success(let payment):
                keys.reset()
                let name = payment.payeeName ?? payees.content?.first(where: { $0.id == payee })?.name ?? ""
                if today && freq == "ONCE" {
                    let failed = (payment.status ?? "").uppercased() == "FAILED"
                    resultText = failed ? ("Payment to \(name) failed", false) : ("Paid \(money.format(payment.amount ?? amount))", true)
                } else {
                    resultText = ("Payment to \(name) scheduled", true)
                }
                app.dataVersion += 1
                await refreshAll()
            case .failure(let error):
                app.report(error)
            }
        }
    }

    // MARK: Scheduled

    @ViewBuilder
    private var scheduledSection: some View {
        StateView(state: scheduled,
                  empty: EmptySpec(title: "No scheduled payments", text: "Recurring and future-dated bill payments show up here.", icon: DBIcon.repeatArrows),
                  onRetry: { Task { await loadScheduled() } }) { items in
            VStack(spacing: 10) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            IconBubble(systemName: item.frequency == "ONCE" ? DBIcon.receipt : DBIcon.repeatArrows, tone: .info)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.payeeName ?? "").dbBody().fontWeight(.semibold)
                                Text([item.frequencyLabel ?? item.frequency, item.fromAccountName].compactMap { $0 }.joined(separator: " · ")).dbCaption()
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(money.format(item.amount)).dbAmount().foregroundColor(DB.onSurface)
                                Pill(text: statusText(item.status), tone: Tone.of(item.status))
                            }
                        }
                        if let next = item.nextPaymentDate, (item.status ?? "").uppercased() == "ACTIVE" {
                            Text("Next payment \(Dates.formatDate(next))").dbCaption()
                        }
                        if let last = item.lastPaymentDate, let result = item.lastResult {
                            Text("Last: \(Dates.formatDate(last)) (\(result))").dbCaption()
                        }
                        if (item.status ?? "").uppercased() == "ACTIVE" {
                            Button("Cancel payment") { cancelTarget = item }
                                .buttonStyle(.dbText)
                                .accessibilityIdentifier("bill_cancel_\(item.id ?? 0)")
                        }
                    }
                    .padding(14)
                    .dbCard()
                }
            }
        }
    }

    private func statusText(_ status: String?) -> String {
        switch (status ?? "").uppercased() {
        case "ACTIVE": return "Active"
        case "COMPLETED": return "Completed"
        case "FAILED": return "Failed"
        case "CANCELLED": return "Cancelled"
        case "PAID": return "Paid"
        default: return status ?? ""
        }
    }

    private func cancel(_ item: ScheduledPayment) {
        guard let id = item.id else { return }
        Task {
            switch await Bank.cancelPayment(id: id) {
            case .success:
                app.showToast("Payment cancelled")
                await refreshAll()
            case .failure(let error):
                app.report(error)
            }
        }
    }

    // MARK: History

    @ViewBuilder
    private var historySection: some View {
        StateView(state: history,
                  empty: EmptySpec(title: "No bill payments yet", text: "Paid and failed bill payments show up here.", icon: DBIcon.receipt),
                  onRetry: { Task { await loadHistory() } }) { items in
            RowsCard {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    if index > 0 { RowDivider() }
                    ListRow(title: item.payeeName,
                            subtitle: [Dates.formatShortDate(item.paymentDate), item.transactionNumber.map { "Transaction \($0)" }]
                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                            icon: DBIcon.receipt, tone: Tone.of(item.status),
                            amountUsd: item.amount.map { -abs($0) },
                            trailingPill: statusText(item.status), trailingPillTone: Tone.of(item.status))
                }
            }
        }
    }

    // MARK: Payees

    @ViewBuilder
    private var payeesSection: some View {
        VStack(spacing: 12) {
            Button {
                showAddPayee = true
            } label: {
                Label("Add payee", systemImage: "plus")
            }
            .buttonStyle(.dbTonal)
            .accessibilityIdentifier("bill_add_payee")

            StateView(state: payees,
                      empty: EmptySpec(title: "No payees yet", text: "Add the companies you pay, like your internet or electricity provider.", icon: DBIcon.receipt),
                      onRetry: { Task { await loadPayees() } }) { items in
                RowsCard {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, payee in
                        if index > 0 { RowDivider() }
                        HStack {
                            ListRow(title: payee.name, subtitle: "Account \(payee.maskedReference ?? "")", icon: DBIcon.bank, tone: .info)
                            Button {
                                deleteTarget = payee
                            } label: {
                                Image(systemName: DBIcon.delete).foregroundColor(DB.error).frame(width: 40, height: 40)
                            }
                            .accessibilityLabel("Delete payee \(payee.name ?? "")")
                            .accessibilityIdentifier("bill_delete_payee_\(payee.id ?? 0)")
                        }
                    }
                }
            }
        }
    }

    private func delete(_ payee: Payee) {
        guard let id = payee.id else { return }
        Task {
            switch await Bank.deletePayee(id: id) {
            case .success:
                app.showToast("\(payee.name ?? "Payee") deleted")
                if payeeId == id { payeeId = nil }
                await loadPayees()
            case .failure(let error):
                app.report(error)
            }
        }
    }

    // MARK: Loading

    private func refreshAll() async {
        await money.refresh()
        async let a: Void = loadPayees()
        async let b: Void = loadScheduled()
        async let c: Void = loadHistory()
        async let d: Void = loadSummaryAndAccounts()
        _ = await (a, b, c, d)
    }

    private func loadSummaryAndAccounts() async {
        if case .success(let s) = await Bank.billPaySummary() { summary = s }
        if case .success(let me) = await Bank.meSummary() {
            checking = (me.accounts ?? []).ofCategory("CHK")
            if fromId == nil || !checking.contains(where: { $0.id == fromId }) { fromId = checking.first?.id }
        }
        if categories.isEmpty, case .success(let list) = await Bank.budgetCategories() { categories = list }
    }

    private func loadPayees() async {
        switch await Bank.payees() {
        case .success(let list):
            payees = list.isEmpty ? .empty : .content(list)
            if payeeId == nil || !list.contains(where: { $0.id == payeeId }) { payeeId = list.first?.id }
        case .failure(let error):
            if payees.content == nil && !error.isSessionExpired { payees = .error(error.message) } else { app.report(error) }
        }
    }

    private func loadScheduled() async {
        switch await Bank.scheduledPayments() {
        case .success(let list): scheduled = list.isEmpty ? .empty : .content(list)
        case .failure(let error):
            if scheduled.content == nil && !error.isSessionExpired { scheduled = .error(error.message) } else { app.report(error) }
        }
    }

    private func loadHistory() async {
        switch await Bank.billPayHistory() {
        case .success(let list): history = list.isEmpty ? .empty : .content(list)
        case .failure(let error):
            if history.content == nil && !error.isSessionExpired { history = .error(error.message) } else { app.report(error) }
        }
    }
}

// MARK: - Add payee

struct AddPayeeSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    let categories: [BudgetCategory]
    let onAdded: (String) -> Void

    @State private var name = ""
    @State private var reference = ""
    @State private var category: String? = "BIL"
    @State private var showErrors = false
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ScreenScroll {
                VStack(spacing: 14) {
                    DBTextField(label: "Payee name", text: $name, placeholder: "e.g. City Power",
                                error: showErrors && name.trimmingCharacters(in: .whitespaces).isEmpty ? "Required" : nil,
                                capitalization: .words, id: "payee_name")
                    DBTextField(label: "Account number at payee", text: $reference, placeholder: "",
                                error: showErrors && !PayValidation.isReference(reference) ? "Use 4–30 letters, digits or dashes" : nil,
                                helper: "4–30 letters, digits or dashes", capitalization: .never, id: "payee_reference")
                    DBPicker(label: "Category",
                             options: (categories.isEmpty ? [BudgetCategory(code: "BIL", name: "Bills")] : categories)
                                .compactMap { c in c.code.map { PickerOption(value: $0, title: c.name ?? $0) } },
                             selection: $category, id: "payee_category")
                    Button {
                        save()
                    } label: {
                        if busy { ProgressView().tint(DB.onPrimary) } else { Text("Save payee") }
                    }
                    .buttonStyle(.dbPrimary)
                    .disabled(busy)
                    .accessibilityIdentifier("payee_save")
                }
                .padding(.top, 8)
            }
            .navigationTitle("Add payee")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }

    private func save() {
        showErrors = true
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, PayValidation.isReference(reference) else { return }
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.addPayee(PayeeRequest(name: trimmed, accountReference: reference, categoryCode: category)) {
            case .success(let payee):
                onAdded(payee.name ?? trimmed)
                dismiss()
            case .failure(let error):
                app.report(error)
            }
        }
    }
}
