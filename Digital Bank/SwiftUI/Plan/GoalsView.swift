//
//  GoalsView.swift
//  Digital Bank
//
//  Savings goals: KPIs, goal cards, create / add money / withdraw / delete.
//

import SwiftUI

enum GoalIcons {
    static func symbol(_ code: String?) -> String {
        switch (code ?? "").uppercased() {
        case "TRIP", "VACATION", "TRAVEL": return "airplane"
        case "CAR": return "car"
        case "HOME", "HOUSE": return "house"
        case "EMERGENCY", "SAFETY": return "cross.case"
        case "EDUCATION", "SCHOOL": return "graduationcap"
        case "WEDDING": return "heart"
        case "GADGET", "TECH", "LAPTOP": return "laptopcomputer"
        case "HOLIDAY", "GIFT": return "gift"
        case "RETIREMENT": return "figure.walk"
        default: return DBIcon.flag
        }
    }
}

struct GoalsView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    @State private var goals: LoadState<[Goal]> = .loading
    @State private var checking: [Account] = []
    @State private var savings: [Account] = []
    @State private var iconCodes: [(code: String, label: String)] = []

    @State private var showNew = false
    @State private var moveTarget: GoalMove?
    @State private var deleteTarget: Goal?
    @State private var celebrate: (name: String, saved: String)?

    struct GoalMove: Identifiable {
        let goal: Goal
        let withdraw: Bool
        var id: String { "\(goal.id ?? 0)-\(withdraw)" }
    }

    var body: some View {
        ScreenScroll(refresh: { await load() }) {
            StateView(state: goals,
                      empty: EmptySpec(title: "No savings goals yet", text: "Create a goal to start saving for a trip, a car, an emergency fund and more.", icon: DBIcon.flag),
                      onRetry: { Task { await load() } }) { list in
                content(list)
            }
            if case .empty = goals {
                Button("New goal") { showNew = true }.buttonStyle(.dbPrimary).accessibilityIdentifier("goals_new_empty")
            }
        }
        .shellBar("Goals")
        .task { await load() }
        .sheet(isPresented: $showNew) {
            NewGoalSheet(icons: iconCodes, savings: savings) { name in
                app.showToast("Goal “\(name)” created")
                Task { await load() }
            }
            .presentationDetents([.large])
        }
        .sheet(item: $moveTarget) { move in
            GoalMoveSheet(goal: move.goal, withdraw: move.withdraw, checking: checking) { message, completed in
                app.showToast(message)
                if completed { celebrate = (move.goal.name ?? "", money.format(move.goal.targetAmount)) }
                app.dataVersion += 1
                Task { await load() }
            }
            .presentationDetents([.medium, .large])
        }
        .alert("Delete “\(deleteTarget?.name ?? "")”?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button("Delete goal", role: .destructive) { if let g = deleteTarget { delete(g) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The goal is removed but the money stays in your savings account.")
        }
        .alert("Goal reached!", isPresented: Binding(get: { celebrate != nil }, set: { if !$0 { celebrate = nil } })) {
            Button("Great!", role: .cancel) {}
        } message: {
            Text("Congratulations — you’ve saved \(celebrate?.saved ?? "") for “\(celebrate?.name ?? "")”.")
        }
    }

    @ViewBuilder
    private func content(_ list: [Goal]) -> some View {
        let saved = list.reduce(Decimal(0)) { $0 + ($1.savedAmount ?? 0) }
        let target = list.reduce(Decimal(0)) { $0 + ($1.targetAmount ?? 0) }
        let active = list.filter { ($0.status ?? "").uppercased() != "COMPLETED" }.count
        let completed = list.count - active

        VStack(spacing: 8) {
            HStack(spacing: 8) {
                StatTile(label: "Saved toward goals", value: money.format(saved), icon: DBIcon.savings, tone: .success,
                         sub: "of \(money.format(target)) in targets", id: "goals_kpi_saved")
            }
            HStack(spacing: 8) {
                StatTile(label: "Active", value: "\(active)", icon: DBIcon.flag, tone: .primary, id: "goals_kpi_active")
                StatTile(label: "Completed", value: "\(completed)", icon: DBIcon.check, tone: .info, id: "goals_kpi_completed")
            }
        }

        SectionHeader(title: "Your goals", action: "New goal", actionId: "goals_new") { showNew = true }
        VStack(spacing: 10) {
            ForEach(list) { goal in goalCard(goal) }
        }
    }

    private func goalCard(_ goal: Goal) -> some View {
        let completed = (goal.status ?? "").uppercased() == "COMPLETED"
        let overdue = goal.overdue == true && !completed
        let percent = Int((goal.percent ?? 0).doubleValue.rounded())
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                IconBubble(systemName: GoalIcons.symbol(goal.icon), tone: completed ? .success : .primary, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.name ?? "").dbTitle()
                    Text(goal.targetDate.map { "Target \(Dates.formatDate($0))" } ?? "No target date").dbCaption()
                }
                Spacer()
                Pill(text: completed ? "Completed" : (overdue ? "Overdue" : "Active"),
                     tone: completed ? .success : (overdue ? .danger : .primary))
            }
            ProgressBarView(value: (goal.percent ?? 0).doubleValue / 100, tone: completed ? .success : .primary)
            HStack {
                Text("\(money.format(goal.savedAmount)) of \(money.format(goal.targetAmount))").dbBody().fontWeight(.semibold)
                Spacer()
                Text("\(percent)%").dbCaption()
            }
            if completed {
                Text("Goal reached 🎉").dbBody().foregroundColor(DB.amountPositive)
            } else {
                Text("\(money.format(goal.remaining)) to go").dbCaption()
                if let monthly = goal.monthlyNeeded, monthly > 0 {
                    Text("\(money.format(monthly)) / month needed").dbCaption()
                }
            }
            if let account = goal.accountName {
                Text("Saving in \(account)").dbCaption()
            }
            HStack(spacing: 8) {
                if !completed {
                    Button("Add money") { moveTarget = GoalMove(goal: goal, withdraw: false) }
                        .buttonStyle(.dbTonal)
                        .accessibilityIdentifier("goal_add_\(goal.id ?? 0)")
                }
                Button("Withdraw") { moveTarget = GoalMove(goal: goal, withdraw: true) }
                    .buttonStyle(.dbSecondary)
                    .disabled((goal.savedAmount ?? 0) <= 0)
                    .accessibilityIdentifier("goal_withdraw_\(goal.id ?? 0)")
                Button {
                    deleteTarget = goal
                } label: {
                    Image(systemName: DBIcon.delete)
                }
                .buttonStyle(.dbDangerText)
                .accessibilityLabel("Delete goal \(goal.name ?? "")")
                .accessibilityIdentifier("goal_delete_\(goal.id ?? 0)")
            }
        }
        .padding(14)
        .dbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("goal_card_\(goal.id ?? 0)")
    }

    private func delete(_ goal: Goal) {
        guard let id = goal.id else { return }
        Task {
            switch await Bank.deleteGoal(id: id) {
            case .success:
                app.showToast("Goal “\(goal.name ?? "")” deleted")
                await load()
            case .failure(let error): app.report(error)
            }
        }
    }

    private func load() async {
        await money.refresh()
        async let accountsResult = Bank.meSummary()
        async let iconsResult = Bank.goalIcons()
        switch await Bank.goals() {
        case .success(let list): goals = list.isEmpty ? .empty : .content(list)
        case .failure(let error):
            if goals.content == nil && !error.isSessionExpired { goals = .error(error.message) } else { app.report(error) }
        }
        if case .success(let me) = await accountsResult {
            checking = (me.accounts ?? []).ofCategory("CHK")
            savings = (me.accounts ?? []).ofCategory("SAV")
        }
        if case .success(let icons) = await iconsResult {
            iconCodes = icons.map { (code: $0.key, label: $0.value) }.sorted { $0.label < $1.label }
        }
    }
}

// MARK: - New goal

struct NewGoalSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var money = MoneyFormat.shared

    let icons: [(code: String, label: String)]
    let savings: [Account]
    let onCreated: (String) -> Void

    @State private var icon: String?
    @State private var name = ""
    @State private var amountText = ""
    @State private var hasDate = false
    @State private var date = Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date()
    @State private var accountId: Int?
    @State private var showErrors = false
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ScreenScroll {
                VStack(spacing: 14) {
                    if savings.isEmpty {
                        Text("You need a savings account to create a goal.").dbCaption()
                    }
                    DBPicker(label: "Category",
                             options: icons.map { PickerOption(value: $0.code, title: $0.label) },
                             selection: $icon, placeholder: "Select category",
                             error: showErrors && icon == nil ? "Please choose a category" : nil, id: "goal_category")
                    DBTextField(label: "Goal name", text: $name, placeholder: "",
                                error: showErrors ? nameError : nil, capitalization: .sentences, id: "goal_name")
                    DBTextField(label: "Target amount", text: $amountText, placeholder: "0.00", prefix: money.current.symbol,
                                error: showErrors ? money.validateInput(amountText) : nil, keyboard: .decimalPad, id: "goal_target")
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Target date (optional)", isOn: $hasDate).tint(DB.primary)
                            .accessibilityIdentifier("goal_has_date")
                        if hasDate {
                            DatePicker("Target date", selection: $date, in: Date()..., displayedComponents: .date)
                                .labelsHidden().datePickerStyle(.compact)
                                .accessibilityIdentifier("goal_date")
                            if showErrors, let e = dateError { Text(e).font(.system(size: 12)).foregroundColor(DB.error) }
                        }
                    }
                    DBPicker(label: "Savings account",
                             options: savings.compactMap { a in a.id.map { PickerOption(value: $0, title: "\(a.name ?? "") · \(TransactionVisuals.shortMask(a.accountNumber)) · \(money.format(a.balance))") } },
                             selection: $accountId, placeholder: "Select account",
                             error: showErrors && accountId == nil ? "Please choose a savings account" : nil, id: "goal_account")
                    Button {
                        create()
                    } label: {
                        if busy { ProgressView().tint(DB.onPrimary) } else { Text("Create goal") }
                    }
                    .buttonStyle(.dbPrimary)
                    .disabled(busy)
                    .accessibilityIdentifier("goal_create")
                }
                .padding(.top, 8)
            }
            .navigationTitle("New savings goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onAppear { if accountId == nil { accountId = savings.first?.id } }
        }
    }

    private var nameError: String? {
        let t = name.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return "Please enter a goal name" }
        return t.count > 40 ? "Name can be at most 40 characters" : nil
    }

    private var dateError: String? {
        hasDate && Calendar.current.startOfDay(for: date) <= Calendar.current.startOfDay(for: Date()) ? "Target date must be in the future" : nil
    }

    private func create() {
        showErrors = true
        guard let icon = icon, let account = accountId, nameError == nil, dateError == nil,
              money.validateInput(amountText) == nil, let target = money.parseInput(amountText) else { return }
        hideKeyboard()
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        busy = true
        Task {
            defer { busy = false }
            let request = GoalRequest(name: trimmed, icon: icon, targetAmount: target,
                                      targetDate: hasDate ? Dates.toApi(date) : nil, savingsAccountId: account)
            switch await Bank.createGoal(request) {
            case .success:
                onCreated(trimmed)
                dismiss()
            case .failure(let error):
                app.report(error)
            }
        }
    }
}

// MARK: - Add money / withdraw

struct GoalMoveSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var money = MoneyFormat.shared

    let goal: Goal
    let withdraw: Bool
    let checking: [Account]
    let onDone: (String, Bool) -> Void

    @State private var accountId: Int?
    @State private var amountText = ""
    @State private var showErrors = false
    @State private var busy = false
    @State private var keys = IdempotencyKeys()

    var body: some View {
        NavigationStack {
            ScreenScroll {
                VStack(alignment: .leading, spacing: 14) {
                    Text(withdraw ? "Up to \(money.format(goal.savedAmount)) available"
                                  : "\(money.format(goal.savedAmount)) saved of \(money.format(goal.targetAmount)) · \(money.format(goal.remaining)) to go")
                        .dbCaption()
                    if checking.isEmpty { Text("You need a checking account for this.").dbCaption() }
                    DBPicker(label: withdraw ? "To checking account" : "From checking account",
                             options: checking.compactMap { a in a.id.map { PickerOption(value: $0, title: "\(a.name ?? "") · \(TransactionVisuals.shortMask(a.accountNumber)) · \(money.format(a.balance))") } },
                             selection: $accountId, placeholder: "Select account",
                             error: showErrors && accountId == nil ? "Please choose a checking account" : nil, id: "goal_move_account")
                    DBTextField(label: "Amount", text: $amountText, placeholder: "0.00", prefix: money.current.symbol,
                                error: showErrors ? amountError : nil, keyboard: .decimalPad, id: "goal_move_amount")
                    Button {
                        submit()
                    } label: {
                        if busy { ProgressView().tint(DB.onPrimary) } else { Text(withdraw ? "Withdraw" : "Add money") }
                    }
                    .buttonStyle(.dbPrimary)
                    .disabled(busy)
                    .accessibilityIdentifier("goal_move_submit")
                }
                .padding(.top, 8)
            }
            .navigationTitle(withdraw ? "Withdraw from \(goal.name ?? "")" : "Add money to \(goal.name ?? "")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onAppear { if accountId == nil { accountId = checking.first?.id } }
        }
    }

    private var amountError: String? {
        if let e = money.validateInput(amountText) { return e }
        if withdraw, let amount = money.parseInput(amountText), amount > (goal.savedAmount ?? 0) {
            return "You can withdraw at most \(money.format(goal.savedAmount))"
        }
        if !withdraw, let amount = money.parseInput(amountText),
           let balance = checking.first(where: { $0.id == accountId })?.balance, amount > balance {
            return "Not enough funds in this account (\(money.format(balance)) available)"
        }
        return nil
    }

    private func submit() {
        showErrors = true
        guard let goalId = goal.id, let account = accountId, amountError == nil, let amount = money.parseInput(amountText) else { return }
        hideKeyboard()
        let request = GoalMoveRequest(checkingAccountId: account, amount: amount)
        let key = keys.key(for: "\(goalId)|\(withdraw)|\(account)|\(amount)")
        let name = goal.name ?? ""
        busy = true
        Task {
            defer { busy = false }
            if withdraw {
                switch await Bank.withdraw(goalId: goalId, request: request, key: key) {
                case .success:
                    onDone("\(money.format(amount)) withdrawn from \(name)", false)
                    dismiss()
                case .failure(let error): app.report(error)
                }
            } else {
                switch await Bank.contribute(goalId: goalId, request: request, key: key) {
                case .success(let result):
                    onDone("\(money.format(amount)) added to \(name)", result.justCompleted == true)
                    dismiss()
                case .failure(let error): app.report(error)
                }
            }
        }
    }
}
