//
//  BudgetsView.swift
//  Digital Bank
//
//  Budgets and insights: KPIs, monthly budgets, spending donut, 6-month trend and top merchants.
//

import SwiftUI

enum ChartPalette {
    static let colors: [Color] = [
        Color(hex: 0x1463FF), Color(hex: 0x12B5A6), Color(hex: 0xF59E0B), Color(hex: 0x8B5CF6),
        Color(hex: 0xEF4444), Color(hex: 0x0EA5E9), Color(hex: 0x84CC16), Color(hex: 0xEC4899)
    ]
    static func color(_ index: Int) -> Color { colors[index % colors.count] }
}

struct DonutChart: View {
    let values: [Double]
    var lineWidth: CGFloat = 26

    var body: some View {
        let total = max(values.reduce(0, +), 0.0001)
        ZStack {
            Circle().stroke(DB.surfaceVariant, lineWidth: lineWidth)
            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                let start = values[0..<index].reduce(0, +) / total
                let end = start + value / total
                Circle()
                    .trim(from: CGFloat(start), to: CGFloat(max(start, end - 0.004)))
                    .stroke(ChartPalette.color(index), style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

struct TrendChart: View {
    let points: [TrendPoint]

    var body: some View {
        let maxValue = max(points.flatMap { [($0.spending ?? 0).doubleValue, ($0.income ?? 0).doubleValue] }.max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(points) { point in
                VStack(spacing: 6) {
                    HStack(alignment: .bottom, spacing: 4) {
                        bar(value: (point.spending ?? 0).doubleValue, maxValue: maxValue, color: DB.primary)
                        bar(value: (point.income ?? 0).doubleValue, maxValue: maxValue, color: DB.secondary)
                    }
                    .frame(height: 120, alignment: .bottom)
                    Text(Dates.shortMonth(point.month, label: point.label)).font(.system(size: 11)).foregroundColor(DB.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Spending versus income for the last \(points.count) months")
    }

    private func bar(value: Double, maxValue: Double, color: Color) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(color)
            .frame(width: 12, height: max(2, CGFloat(value / maxValue) * 120))
    }
}

struct BudgetsView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    @State private var months: [String] = []
    @State private var month: String?
    @State private var insights: LoadState<Insights> = .loading
    @State private var categories: [BudgetCategory] = []
    @State private var editor: BudgetEditorTarget?
    @State private var deleteTarget: Budget?

    struct BudgetEditorTarget: Identifiable {
        let budget: Budget?
        var id: String { budget?.categoryCode ?? "new" }
    }

    var body: some View {
        ScreenScroll(refresh: { await load() }) {
            if !months.isEmpty {
                DBPicker(label: "Month",
                         options: months.map { PickerOption(value: $0, title: Dates.formatMonth($0, long: true)) },
                         selection: Binding(get: { month }, set: { month = $0; Task { await loadInsights() } }),
                         id: "budgets_month")
                    .padding(.bottom, 12)
            }
            StateView(state: insights, empty: EmptySpec(title: "No data", text: nil, icon: DBIcon.chart),
                      onRetry: { Task { await load() } }) { data in
                content(data)
            }
        }
        .shellBar("Budgets")
        .task { await load() }
        .sheet(item: $editor) { target in
            BudgetEditorSheet(existing: target.budget, categories: availableCategories(editing: target.budget)) { name in
                app.showToast("Budget for \(name) saved")
                Task { await loadInsights() }
            }
            .presentationDetents([.medium])
        }
        .alert("Delete the \(deleteTarget?.categoryName ?? "") budget?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button("Delete", role: .destructive) { if let b = deleteTarget { delete(b) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your transactions are not affected.")
        }
    }

    private func availableCategories(editing: Budget?) -> [BudgetCategory] {
        if let editing = editing {
            return [BudgetCategory(code: editing.categoryCode, name: editing.categoryName)]
        }
        let used = Set((insights.content?.budgets ?? []).compactMap { $0.categoryCode })
        return categories.filter { $0.code != "INC" && !used.contains($0.code ?? "") }
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ data: Insights) -> some View {
        let budgets = data.budgets ?? []
        let over = budgets.filter { ($0.status ?? "").uppercased() == "OVER" }.count

        VStack(spacing: 8) {
            HStack(spacing: 8) {
                StatTile(label: "Spent", value: money.format(data.totalSpent), icon: DBIcon.up, tone: .warning,
                         sub: "\(data.transactionCount ?? 0) transactions", id: "budgets_kpi_spent")
                StatTile(label: "Income", value: money.format(data.totalIncome), icon: DBIcon.down, tone: .success, id: "budgets_kpi_income")
            }
            HStack(spacing: 8) {
                StatTile(label: "Net cash flow", value: money.format(data.netCashFlow), icon: DBIcon.swap, tone: .primary, id: "budgets_kpi_net")
                StatTile(label: "Budgets", value: budgets.isEmpty ? "No budgets" : "\(budgets.count - over) on track",
                         icon: DBIcon.plan, tone: over > 0 ? .danger : .info,
                         sub: budgets.isEmpty ? nil : "\(over) over budget", id: "budgets_kpi_status")
            }
        }

        SectionHeader(title: "Monthly budgets", action: "Add budget", actionId: "budgets_add") {
            if availableCategories(editing: nil).isEmpty {
                app.showToast("Every category already has a budget.")
            } else {
                editor = BudgetEditorTarget(budget: nil)
            }
        }
        if budgets.isEmpty {
            EmptyStateView(spec: EmptySpec(title: "No budgets yet", text: "Set a monthly limit for a spending category to track it here.", icon: DBIcon.plan))
        } else {
            VStack(spacing: 10) {
                ForEach(budgets) { budget in budgetCard(budget) }
            }
        }

        SectionHeader(title: "Spending by category")
        categoryCard(data)

        SectionHeader(title: "Spending vs income (6 months)")
        VStack(alignment: .leading, spacing: 10) {
            if (data.trend ?? []).isEmpty {
                Text("No history yet.").dbCaption()
            } else {
                TrendChart(points: data.trend ?? [])
                HStack(spacing: 16) {
                    legend(DB.primary, "Spending")
                    legend(DB.secondary, "Income")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dbCard(padding: 16)

        SectionHeader(title: "Top merchants")
        if (data.topMerchants ?? []).isEmpty {
            Text("No merchants this month.").dbCaption()
        } else {
            RowsCard {
                ForEach(Array((data.topMerchants ?? []).enumerated()), id: \.offset) { index, merchant in
                    if index > 0 { RowDivider() }
                    ListRow(title: merchant.name,
                            subtitle: (merchant.count ?? 0) == 1 ? "1 transaction" : "\(merchant.count ?? 0) transactions",
                            icon: DBIcon.card, tone: .neutral, amountUsd: merchant.amount, signed: false)
                }
            }
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(text).dbCaption()
        }
    }

    private func budgetCard(_ budget: Budget) -> some View {
        let status = (budget.status ?? "").uppercased()
        let tone: Tone = status == "OVER" ? .danger : (status == "WARNING" ? .warning : .success)
        let label = status == "OVER" ? "Over budget" : (status == "WARNING" ? "Almost there" : "On track")
        let percent = (budget.percent ?? 0).doubleValue / 100
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(budget.categoryName ?? "").dbTitle()
                Spacer()
                Pill(text: label, tone: tone)
            }
            ProgressBarView(value: percent, tone: tone)
            HStack {
                Text("\(money.format(budget.spent)) of \(money.format(budget.limit))").dbBody().fontWeight(.semibold)
                Spacer()
                if status == "OVER", let over = budget.overBy {
                    Text("Over by \(money.format(over))").dbCaption().foregroundColor(DB.error)
                } else {
                    Text("\(money.format(budget.remaining)) left").dbCaption()
                }
            }
            HStack(spacing: 8) {
                Button("Edit limit") { editor = BudgetEditorTarget(budget: budget) }
                    .buttonStyle(.dbText)
                    .accessibilityLabel("Edit limit for \(budget.categoryName ?? "")")
                    .accessibilityIdentifier("budget_edit_\(budget.categoryCode ?? "")")
                Spacer()
                Button {
                    deleteTarget = budget
                } label: { Image(systemName: DBIcon.delete) }
                    .buttonStyle(.dbDangerText)
                    .accessibilityLabel("Delete budget for \(budget.categoryName ?? "")")
                    .accessibilityIdentifier("budget_delete_\(budget.categoryCode ?? "")")
            }
        }
        .padding(14)
        .dbCard()
    }

    private func categoryCard(_ data: Insights) -> some View {
        let spend = data.spendingByCategory ?? []
        let total = spend.reduce(0.0) { $0 + ($1.amount ?? 0).doubleValue }
        return Group {
            if spend.isEmpty {
                Text("No spending this month.").dbCaption().frame(maxWidth: .infinity, alignment: .leading).dbCard(padding: 16)
            } else {
                VStack(spacing: 14) {
                    ZStack {
                        DonutChart(values: spend.map { ($0.amount ?? 0).doubleValue })
                        VStack(spacing: 2) {
                            Text("Spent").dbCaption()
                            Text(money.format(data.totalSpent)).font(.system(size: 18, weight: .bold)).monospacedDigit().foregroundColor(DB.onSurface)
                        }
                    }
                    .frame(width: 190, height: 190)
                    VStack(spacing: 10) {
                        ForEach(Array(spend.enumerated()), id: \.offset) { index, item in
                            HStack(spacing: 10) {
                                Circle().fill(ChartPalette.color(index)).frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name ?? "").dbBody()
                                    Text("\(item.count ?? 0) transactions · \(total > 0 ? Int((((item.amount ?? 0).doubleValue / total) * 100).rounded()) : 0)%").dbCaption()
                                }
                                Spacer()
                                Text(money.format(item.amount)).dbAmount().foregroundColor(DB.onSurface)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .dbCard(padding: 16)
            }
        }
    }

    // MARK: Actions & loading

    private func delete(_ budget: Budget) {
        guard let id = budget.id else { return }
        Task {
            switch await Bank.deleteBudget(id: id) {
            case .success:
                app.showToast("Budget for \(budget.categoryName ?? "") deleted")
                await loadInsights()
            case .failure(let error): app.report(error)
            }
        }
    }

    private func load() async {
        await money.refresh()
        if case .success(let list) = await Bank.insightMonths() {
            months = list
            if month == nil || !list.contains(month ?? "") { month = list.first }
        }
        if case .success(let list) = await Bank.budgetCategories() { categories = list }
        await loadInsights()
    }

    private func loadInsights() async {
        switch await Bank.insights(month: month) {
        case .success(let data):
            insights = .content(data)
            if month == nil { month = data.month }
        case .failure(let error):
            if insights.content == nil && !error.isSessionExpired { insights = .error(error.message) } else { app.report(error) }
        }
    }
}

// MARK: - Add / edit budget

struct BudgetEditorSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var money = MoneyFormat.shared

    let existing: Budget?
    let categories: [BudgetCategory]
    let onSaved: (String) -> Void

    @State private var category: String?
    @State private var limitText = ""
    @State private var showErrors = false
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ScreenScroll {
                VStack(spacing: 14) {
                    DBPicker(label: "Category",
                             options: categories.compactMap { c in c.code.map { PickerOption(value: $0, title: c.name ?? $0) } },
                             selection: $category, placeholder: "Select category",
                             error: showErrors && category == nil ? "Please choose a category" : nil, id: "budget_category")
                        .disabled(existing != nil)
                    DBTextField(label: "Monthly limit", text: $limitText, placeholder: "0.00", prefix: money.current.symbol,
                                error: showErrors ? money.validateInput(limitText) : nil, keyboard: .decimalPad, id: "budget_limit")
                    Button {
                        save()
                    } label: {
                        if busy { ProgressView().tint(DB.onPrimary) } else { Text("Save") }
                    }
                    .buttonStyle(.dbPrimary)
                    .disabled(busy)
                    .accessibilityIdentifier("budget_save")
                }
                .padding(.top, 8)
            }
            .navigationTitle(existing == nil ? "Add a budget" : "Edit \(existing?.categoryName ?? "") budget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onAppear {
                category = existing?.categoryCode ?? category
                if let limit = existing?.limit, limitText.isEmpty { limitText = money.toInputText(limit) }
            }
        }
    }

    private func save() {
        showErrors = true
        guard let code = category, money.validateInput(limitText) == nil, let limit = money.parseInput(limitText) else { return }
        hideKeyboard()
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.setBudget(categoryCode: code, limit: limit) {
            case .success:
                onSaved(categories.first(where: { $0.code == code })?.name ?? code)
                dismiss()
            case .failure(let error): app.report(error)
            }
        }
    }
}
