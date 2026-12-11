//
//  LoansView.swift
//  Digital Bank
//
//  Loans: My loans, Apply (live quote + instant decision), Applications; loan payment and application detail.
//

import SwiftUI

struct LoansView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    fileprivate enum Tab: Hashable { case mine, apply, applications }

    @State private var tab: Tab = .mine
    @State private var loans: LoadState<[LoanAccount]> = .loading
    @State private var applications: LoadState<[LoanApplication]> = .loading

    var body: some View {
        ScreenScroll(refresh: { await loadAll() }) {
            DBSegmented(options: [PickerOption(value: Tab.mine, title: "My loans"),
                                  PickerOption(value: Tab.apply, title: "Apply"),
                                  PickerOption(value: Tab.applications, title: "Applications")],
                        selection: $tab, idPrefix: "loans_tab")
                .padding(.bottom, 14)
            switch tab {
            case .mine: myLoans
            case .apply:
                LoanApplyForm(onFinished: { destination in
                    Task { await loadAll() }
                    tab = destination
                })
            case .applications: applicationsList
            }
        }
        .shellBar("Loans")
        .task { await loadAll() }
    }

    // MARK: My loans

    @ViewBuilder
    private var myLoans: some View {
        StateView(state: loans,
                  empty: EmptySpec(title: "No loans yet", text: "Personal, auto and home loans with an instant decision.", icon: DBIcon.bank),
                  onRetry: { Task { await loadAll() } }) { list in
            VStack(spacing: 12) {
                ForEach(list) { loan in loanCard(loan) }
            }
        }
        if case .empty = loans {
            Button("Apply for a loan") { tab = .apply }
                .buttonStyle(.dbPrimary).accessibilityIdentifier("loans_apply_cta")
        }
    }

    private func loanCard(_ loan: LoanAccount) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                IconBubble(systemName: DBIcon.bank, tone: .warning, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(loan.name ?? "").dbTitle()
                    Text(TransactionVisuals.maskAccountNumber(loan.accountNumber)).dbCaption()
                }
                Spacer()
            }
            Text("Balance owed").dbCaption()
            Text(money.format(loan.balance)).font(.system(size: 26, weight: .bold)).monospacedDigit().foregroundColor(DB.onSurface)
            ProgressBarView(value: (loan.percentPaid ?? 0).doubleValue / 100, tone: .success)
            Text("\(Int((loan.percentPaid ?? 0).doubleValue.rounded()))% paid").dbCaption()
            HStack(spacing: 8) {
                StatTile(label: "Original amount", value: money.format(loan.originalAmount), icon: DBIcon.bank, tone: .neutral)
                StatTile(label: "Rate", value: "\(loan.rate.map { "\($0)" } ?? "—")% APR", icon: DBIcon.chart, tone: .info)
                StatTile(label: "Monthly due", value: money.format(loan.monthlyDue), icon: DBIcon.repeatArrows, tone: .warning)
            }
            Button("Make a payment") { app.open(.loanPayment(loan)) }
                .buttonStyle(.dbPrimary)
                .disabled((loan.balance ?? 0) <= 0)
                .accessibilityIdentifier("loan_pay_\(loan.id ?? 0)")
        }
        .padding(16)
        .dbCard()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(loan.name ?? "") \(TransactionVisuals.shortMask(loan.accountNumber)), balance owed \(money.format(loan.balance))")
    }

    // MARK: Applications

    @ViewBuilder
    private var applicationsList: some View {
        StateView(state: applications,
                  empty: EmptySpec(title: "No applications", text: "Loan applications you submit appear here with their decision.", icon: DBIcon.receipt),
                  onRetry: { Task { await loadAll() } }) { list in
            RowsCard {
                ForEach(Array(list.enumerated()), id: \.offset) { index, item in
                    if index > 0 { RowDivider() }
                    Button { app.open(.loanApplicationDetail(item)) } label: {
                        ListRow(title: item.productName,
                                subtitle: "\(money.format(item.amount)) · \(item.termMonths ?? 0) months",
                                icon: DBIcon.bank, tone: Tone.of(item.status),
                                meta: item.createdDate.map { "Applied \(Dates.formatShortDate($0))" },
                                trailingPill: item.statusLabel ?? item.status, trailingPillTone: Tone.of(item.status),
                                showChevron: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("loan_application_\(item.id ?? 0)")
                }
            }
        }
    }

    private func loadAll() async {
        await money.refresh()
        async let l = Bank.loans()
        async let a = Bank.loanApplications()
        switch await l {
        case .success(let list): loans = list.isEmpty ? .empty : .content(list)
        case .failure(let error):
            if loans.content == nil && !error.isSessionExpired { loans = .error(error.message) } else { app.report(error) }
        }
        switch await a {
        case .success(let list): applications = list.isEmpty ? .empty : .content(list)
        case .failure(let error):
            if applications.content == nil && !error.isSessionExpired { applications = .error(error.message) } else { app.report(error) }
        }
    }
}

// MARK: - Apply form

private struct LoanApplyForm: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    let onFinished: (LoansView.Tab) -> Void

    @State private var products: [LoanProduct] = []
    @State private var employment: [(code: String, label: String)] = []
    @State private var checking: [Account] = []
    @State private var loaded = false
    @State private var loadError: String?

    @State private var productCode: String?
    @State private var amountText = ""
    @State private var term = 12
    @State private var quote: LoanQuote?
    @State private var quoteLoading = false
    @State private var showSchedule = false
    @State private var incomeText = ""
    @State private var debtsText = ""
    @State private var employmentCode: String?
    @State private var purpose = ""
    @State private var depositId: Int?
    @State private var showErrors = false
    @State private var busy = false
    @State private var outcome: LoanApplication?

    private var product: LoanProduct? { products.first(where: { $0.code == productCode }) }

    var body: some View {
        Group {
            if let outcome = outcome {
                outcomeView(outcome)
            } else if let error = loadError {
                VStack(spacing: 12) {
                    Text(error).dbCaption()
                    Button("Try again") { Task { await load() } }.buttonStyle(.dbTonal)
                }
            } else if !loaded {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 48)
            } else {
                form
            }
        }
        .task { await load() }
    }

    // MARK: Form

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("1. Choose a loan").dbTitle()
            VStack(spacing: 8) {
                ForEach(products) { p in
                    Button { select(p) } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name ?? "").dbBody().fontWeight(.semibold)
                                if let tagline = p.tagline { Text(tagline).dbCaption() }
                                Text("\(money.format(p.minAmount)) – \(money.format(p.maxAmount)) · \(p.minTerm ?? 0)–\(p.maxTerm ?? 0) months").dbCaption()
                            }
                            Spacer()
                            Image(systemName: p.code == productCode ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(p.code == productCode ? DB.primary : DB.outlineStrong)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity)
                        .background(p.code == productCode ? DB.primaryContainer : DB.surface)
                        .clipShape(RoundedRectangle(cornerRadius: DB.radiusCard, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: DB.radiusCard, style: .continuous)
                            .stroke(p.code == productCode ? DB.primary : DB.outline, lineWidth: p.code == productCode ? 1.5 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("loan_product_\(p.code ?? "")")
                }
                if showErrors && productCode == nil {
                    Text("Choose a loan product").font(.system(size: 12)).foregroundColor(DB.error)
                }
            }

            if let p = product {
                Text("2. Amount and term").dbTitle().padding(.top, 8)
                DBTextField(label: "Loan amount", text: $amountText, placeholder: "0.00", prefix: money.current.symbol,
                            error: showErrors ? amountError(p) : nil,
                            helper: "Between \(money.format(p.minAmount)) and \(money.format(p.maxAmount))",
                            keyboard: .decimalPad, id: "loan_amount")
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Term").font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                        Text("\(term) months").dbBody().fontWeight(.semibold).accessibilityIdentifier("loan_term_value")
                    }
                    Spacer()
                    Stepper("Term", onIncrement: { stepTerm(+1, p) }, onDecrement: { stepTerm(-1, p) })
                        .labelsHidden()
                        .accessibilityIdentifier("loan_term_stepper")
                }
                .padding(14)
                .dbCard()

                quoteCard
                    .task(id: quoteKey) { await refreshQuote() }

                Text("3. About you").dbTitle().padding(.top, 8)
                DBTextField(label: "Annual income", text: $incomeText, placeholder: "0.00", prefix: money.current.symbol,
                            error: showErrors ? positiveError(incomeText) : nil, keyboard: .decimalPad, id: "loan_income")
                DBTextField(label: "Monthly debt payments", text: $debtsText, placeholder: "0.00", prefix: money.current.symbol,
                            error: showErrors ? debtsError : nil,
                            helper: "Rent/mortgage, cards, other loans. Enter 0 if none.", keyboard: .decimalPad, id: "loan_debts")
                DBPicker(label: "Employment status", options: employment.map { PickerOption(value: $0.code, title: $0.label) },
                         selection: $employmentCode, placeholder: "Select",
                         error: showErrors && employmentCode == nil ? "Choose your employment status" : nil, id: "loan_employment")
                DBTextField(label: "Purpose (optional)", text: $purpose, placeholder: "",
                            error: showErrors && purpose.count > 200 ? "Purpose can be at most 200 characters" : nil, id: "loan_purpose")
                if checking.isEmpty {
                    Text("You need a checking account to receive a loan.").font(.system(size: 13)).foregroundColor(DB.error)
                }
                DBPicker(label: "Deposit funds to",
                         options: checking.compactMap { a in a.id.map { PickerOption(value: $0, title: "\(a.name ?? "") · \(TransactionVisuals.shortMask(a.accountNumber))") } },
                         selection: $depositId, placeholder: "Select account",
                         error: showErrors && depositId == nil ? "Choose a checking account" : nil, id: "loan_deposit")
                Text("Submitting runs an instant decision. Approved loans are funded straight into the account you choose.").dbCaption()
                Button {
                    submit(p)
                } label: {
                    if busy { ProgressView().tint(DB.onPrimary) } else { Text("Submit application") }
                }
                .buttonStyle(.dbPrimary)
                .disabled(busy)
                .accessibilityIdentifier("loan_submit")
            }
        }
    }

    // MARK: Quote

    private var quoteKey: String { "\(productCode ?? "")|\(amountText)|\(term)" }

    @ViewBuilder
    private var quoteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your estimate").dbTitle()
            if let q = quote {
                Text(money.format(q.monthlyPayment)).font(.system(size: 28, weight: .bold)).monospacedDigit().foregroundColor(DB.onSurface)
                Text("Monthly payment · \(q.rate.map { "\($0)" } ?? "")% APR fixed").dbCaption()
                HStack {
                    VStack(alignment: .leading) { Text("Total interest").dbCaption(); Text(money.format(q.totalInterest)).dbBody().fontWeight(.semibold) }
                    Spacer()
                    VStack(alignment: .trailing) { Text("Total paid").dbCaption(); Text(money.format(q.totalPaid)).dbBody().fontWeight(.semibold) }
                }
                if let schedule = q.schedule, !schedule.isEmpty {
                    Button(showSchedule ? "Hide payment schedule" : "Show payment schedule (\(schedule.count) payments)") { showSchedule.toggle() }
                        .buttonStyle(.dbText)
                        .accessibilityIdentifier("loan_schedule_toggle")
                    if showSchedule { scheduleTable(schedule) }
                }
            } else {
                Text(quoteLoading ? "Updating your estimate…" : "Enter an amount and term to see your payment.").dbCaption()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .dbCard()
    }

    private func scheduleTable(_ lines: [LoanScheduleLine]) -> some View {
        VStack(spacing: 4) {
            HStack {
                ForEach(["#", "Payment", "Principal", "Interest", "Balance"], id: \.self) { h in
                    Text(h).font(.system(size: 11, weight: .bold)).foregroundColor(DB.onSurfaceVariant).frame(maxWidth: .infinity, alignment: h == "#" ? .leading : .trailing)
                }
            }
            ForEach(lines) { line in
                HStack {
                    Text("\(line.month ?? 0)").frame(maxWidth: .infinity, alignment: .leading)
                    Text(money.format(line.payment)).frame(maxWidth: .infinity, alignment: .trailing)
                    Text(money.format(line.principal)).frame(maxWidth: .infinity, alignment: .trailing)
                    Text(money.format(line.interest)).frame(maxWidth: .infinity, alignment: .trailing)
                    Text(money.format(line.balance)).frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.system(size: 11)).monospacedDigit().foregroundColor(DB.onSurface)
            }
        }
    }

    private func refreshQuote() async {
        guard let p = product, let code = p.code, amountError(p) == nil, let amount = money.parseInput(amountText) else {
            quote = nil
            return
        }
        quoteLoading = true
        try? await Task.sleep(nanoseconds: 400_000_000)
        if Task.isCancelled { return }
        defer { quoteLoading = false }
        if case .success(let q) = await Bank.loanQuote(LoanQuoteRequest(productCode: code, amount: amount, termMonths: term)) {
            if !Task.isCancelled { quote = q }
        } else {
            quote = nil
        }
    }

    // MARK: Validation & actions

    private func amountError(_ p: LoanProduct) -> String? {
        if money.validateInput(amountText) != nil { return "Enter a valid amount" }
        guard let usd = money.parseInput(amountText) else { return "Enter a valid amount" }
        if let min = p.minAmount, usd < min { return "The minimum for this loan is \(money.format(min))" }
        if let max = p.maxAmount, usd > max { return "The maximum for this loan is \(money.format(max))" }
        return nil
    }

    private func positiveError(_ text: String) -> String? { money.validateInput(text) }

    private var debtsError: String? {
        if debtsText.trimmingCharacters(in: .whitespaces).isEmpty { return "Enter 0 or a valid amount" }
        return money.parseNonNegative(debtsText) == nil ? "Enter 0 or a valid amount" : nil
    }

    private func termStep(_ p: LoanProduct) -> Int {
        let range = (p.maxTerm ?? 12) - (p.minTerm ?? 12)
        return range >= 120 ? 12 : 1
    }

    private func stepTerm(_ direction: Int, _ p: LoanProduct) {
        let minT = p.minTerm ?? 1, maxT = p.maxTerm ?? 120
        term = Swift.min(maxT, Swift.max(minT, term + direction * termStep(p)))
    }

    private func select(_ p: LoanProduct) {
        productCode = p.code
        if let amount = p.defaultAmount { amountText = money.toInputText(amount) }
        term = p.defaultTerm ?? p.minTerm ?? 12
        quote = nil
    }

    private func submit(_ p: LoanProduct) {
        showErrors = true
        guard let code = p.code, amountError(p) == nil, positiveError(incomeText) == nil, debtsError == nil,
              let employmentCode = employmentCode, purpose.count <= 200, let deposit = depositId,
              let amount = money.parseInput(amountText), let income = money.parseInput(incomeText),
              let debts = money.parseNonNegative(debtsText) else {
            app.showToast("Please fix the highlighted fields.")
            return
        }
        hideKeyboard()
        let trimmed = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = LoanApplicationRequest(productCode: code, amount: amount, termMonths: term, annualIncome: income,
                                             monthlyDebts: debts, employmentStatus: employmentCode,
                                             depositAccountId: deposit, purpose: trimmed.isEmpty ? nil : trimmed)
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.applyForLoan(request) {
            case .success(let application):
                outcome = application
                app.dataVersion += 1
                await app.refreshBadge()
            case .failure(let error): app.report(error)
            }
        }
    }

    // MARK: Outcome

    private func outcomeView(_ a: LoanApplication) -> some View {
        let status = (a.status ?? "").uppercased()
        let funded = status == "APPROVED" || status == "FUNDED"
        let declined = status == "DECLINED" || status == "REJECTED"
        let title = funded ? "Approved & funded" : (declined ? "Not approved" : "Under review")
        let message: String
        if funded {
            message = "\(money.format(a.amount)) was deposited to \(checking.first(where: { $0.id == depositId })?.name ?? "your account"). Your first payment of \(money.format(a.monthlyPayment)) is due next month."
        } else if declined {
            message = a.decisionReason ?? "We couldn't approve this application."
        } else {
            message = "Your application for \(money.format(a.amount)) needs a closer look. You'll get a notification when we decide."
        }
        return VStack(spacing: 14) {
            SuccessCard(title: title, detail: message,
                        icon: funded ? DBIcon.check : (declined ? DBIcon.warning : DBIcon.info),
                        tone: funded ? .success : (declined ? .danger : .warning))
            if funded {
                Button("View my loans") { reset(); onFinished(.mine) }.buttonStyle(.dbPrimary).accessibilityIdentifier("loan_view_loans")
            } else {
                Button("View applications") { reset(); onFinished(.applications) }.buttonStyle(.dbPrimary).accessibilityIdentifier("loan_view_applications")
            }
            Button("Start a new application") { reset() }.buttonStyle(.dbSecondary).accessibilityIdentifier("loan_new_application")
        }
    }

    private func reset() {
        outcome = nil; productCode = nil; amountText = ""; incomeText = ""; debtsText = ""; employmentCode = nil
        purpose = ""; quote = nil; showErrors = false; showSchedule = false
    }

    private func load() async {
        loadError = nil
        async let me = Bank.meSummary()
        switch await Bank.loanProducts() {
        case .success(let response):
            products = response.products ?? []
            employment = (response.employmentStatuses ?? [:]).map { (code: $0.key, label: $0.value) }.sorted { $0.label < $1.label }
            loaded = true
        case .failure(let error):
            if !error.isSessionExpired { loadError = error.message }
        }
        if case .success(let summary) = await me {
            checking = (summary.accounts ?? []).ofCategory("CHK")
            if depositId == nil { depositId = checking.first?.id }
        }
    }
}

// MARK: - Loan payment

struct LoanPaymentView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    let loan: LoanAccount

    private enum Option: Hashable { case monthly, payoff, other }

    @State private var checking: [Account] = []
    @State private var fromId: Int?
    @State private var option: Option?
    @State private var amountText = ""
    @State private var showErrors = false
    @State private var busy = false
    @State private var paid: LoanPaymentResult?
    @State private var keys = IdempotencyKeys()

    var body: some View {
        ScreenScroll {
            if let paid = paid {
                let remaining = paid.loan?.balance ?? 0
                VStack(spacing: 14) {
                    SuccessCard(title: remaining <= 0 ? "Paid off" : (paid.message ?? "Payment made"),
                                detail: "Balance owed now: \(money.format(remaining))")
                    Button("Done") { app.pop() }.buttonStyle(.dbPrimary).accessibilityIdentifier("loan_payment_done")
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    Text("\(loan.name ?? "") \(TransactionVisuals.shortMask(loan.accountNumber))").dbTitle()
                    Text("Balance owed \(money.format(loan.balance))").dbCaption()
                    DBPicker(label: "Pay from",
                             options: checking.compactMap { a in a.id.map { PickerOption(value: $0, title: "\(a.name ?? "") · \(TransactionVisuals.shortMask(a.accountNumber)) · \(money.format(a.balance))") } },
                             selection: $fromId, placeholder: "Select account",
                             error: showErrors && fromId == nil ? "Choose a checking account" : nil, id: "loan_pay_from")
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Amount").font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                        optionRow(.monthly, "Monthly payment (\(money.format(loan.monthlyDue)))")
                        optionRow(.payoff, "Pay off the loan (\(money.format(loan.balance)))")
                        optionRow(.other, "Other amount")
                        if showErrors && option == nil {
                            Text("Choose how much to pay").font(.system(size: 12)).foregroundColor(DB.error)
                        }
                    }
                    if option == .other {
                        DBTextField(label: "Payment amount", text: $amountText, placeholder: "0.00", prefix: money.current.symbol,
                                    error: showErrors ? otherError : nil, keyboard: .decimalPad, id: "loan_pay_amount")
                    }
                    Button {
                        submit()
                    } label: {
                        if busy { ProgressView().tint(DB.onPrimary) } else { Text("Pay now") }
                    }
                    .buttonStyle(.dbPrimary).disabled(busy)
                    .accessibilityIdentifier("loan_pay_submit")
                }
            }
        }
        .shellBar("Loan payment")
        .task {
            await money.refresh()
            if case .success(let me) = await Bank.meSummary() {
                checking = (me.accounts ?? []).ofCategory("CHK")
                if fromId == nil { fromId = checking.first?.id }
            }
        }
    }

    private func optionRow(_ value: Option, _ title: String) -> some View {
        Button { option = value } label: {
            HStack {
                Image(systemName: option == value ? "largecircle.fill.circle" : "circle")
                    .foregroundColor(option == value ? DB.primary : DB.outlineStrong)
                Text(title).dbBody()
                Spacer()
            }
            .padding(12)
            .dbCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("loan_pay_option_\(value == .monthly ? "monthly" : (value == .payoff ? "payoff" : "other"))")
    }

    private var otherError: String? {
        if let e = money.validateInput(amountText) { return e }
        if let usd = money.parseInput(amountText), usd > (loan.balance ?? 0) {
            return "The amount can't be more than the balance owed (\(money.format(loan.balance)))"
        }
        return nil
    }

    private func submit() {
        showErrors = true
        guard let from = fromId, let option = option, let id = loan.id else { return }
        var request: LoanPaymentRequest
        switch option {
        case .monthly: request = LoanPaymentRequest(fromAccountId: from, amount: nil, preset: "MONTHLY")
        case .payoff: request = LoanPaymentRequest(fromAccountId: from, amount: nil, preset: "PAYOFF")
        case .other:
            guard otherError == nil, let usd = money.parseInput(amountText) else { return }
            request = LoanPaymentRequest(fromAccountId: from, amount: usd, preset: nil)
        }
        hideKeyboard()
        let key = keys.key(for: "\(id)|\(from)|\(option)|\(amountText)")
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.payLoan(id: id, request: request, key: key) {
            case .success(let result):
                keys.reset()
                paid = result
                app.dataVersion += 1
            case .failure(let error): app.report(error)
            }
        }
    }
}

// MARK: - Application detail

struct LoanApplicationDetailView: View {
    @ObservedObject private var money = MoneyFormat.shared

    let application: LoanApplication

    var body: some View {
        ScreenScroll {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(application.productName ?? "").dbTitle()
                        Text("Application #\(application.id ?? 0)").dbCaption()
                    }
                    Spacer()
                    Pill(text: application.statusLabel ?? application.status ?? "", tone: Tone.of(application.status))
                }
                VStack(spacing: 0) {
                    row("Amount", money.format(application.amount))
                    RowDivider().padding(.leading, 14)
                    row("Term", "\(application.termMonths ?? 0) months")
                    RowDivider().padding(.leading, 14)
                    row("Rate", application.rate.map { "\($0)% APR" } ?? "—")
                    RowDivider().padding(.leading, 14)
                    row("Monthly payment", money.format(application.monthlyPayment))
                    RowDivider().padding(.leading, 14)
                    row("Debt-to-income", application.dti.map { "\($0)%" } ?? "—")
                    RowDivider().padding(.leading, 14)
                    row("Applied", Dates.formatDate(application.createdDate))
                    if let decided = application.decidedDate {
                        RowDivider().padding(.leading, 14)
                        row("Decided", Dates.formatDate(decided))
                    }
                    if let reason = application.decisionReason {
                        RowDivider().padding(.leading, 14)
                        row("Decision", reason)
                    }
                }
                .dbCard()
            }
        }
        .shellBar("Application")
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).dbCaption()
            Spacer(minLength: 16)
            Text(value).dbBody().fontWeight(.semibold).multilineTextAlignment(.trailing)
        }
        .padding(14)
    }
}
