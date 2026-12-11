//
//  RecurringView.swift
//  Digital Bank
//
//  Recurring charges (subscriptions / regular bills) with "Dispute last charge".
//

import SwiftUI

struct RecurringView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    @State private var state: LoadState<RecurringSummary> = .loading

    var body: some View {
        ScreenScroll(refresh: { await load() }) {
            StateView(state: state,
                      empty: EmptySpec(title: "No recurring charges found",
                                       text: "Subscriptions and regular bills will appear here once we spot them in your transactions.",
                                       icon: DBIcon.repeatArrows),
                      onRetry: { Task { await load() } }) { summary in
                content(summary)
            }
        }
        .shellBar("Recurring")
        .task { await load() }
    }

    @ViewBuilder
    private func content(_ summary: RecurringSummary) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                StatTile(label: "Per month", value: money.format(summary.monthlyTotal), icon: DBIcon.repeatArrows, tone: .warning,
                         sub: "\(money.format(summary.annualTotal)) per year", id: "recurring_kpi_monthly")
            }
            HStack(spacing: 8) {
                StatTile(label: "Active subscriptions", value: "\(summary.activeCount ?? 0)", icon: DBIcon.check, tone: .success, id: "recurring_kpi_active")
                StatTile(label: "Price increases", value: "\(summary.priceIncreaseCount ?? 0)", icon: DBIcon.warning,
                         tone: (summary.priceIncreaseCount ?? 0) > 0 ? .danger : .neutral, id: "recurring_kpi_increases")
            }
        }

        let charges = summary.charges ?? []
        SectionHeader(title: "Recurring charges")
        if charges.isEmpty {
            EmptyStateView(spec: EmptySpec(title: "No recurring charges found",
                                           text: "Subscriptions and regular bills will appear here once we spot them in your transactions.",
                                           icon: DBIcon.repeatArrows))
        } else {
            VStack(spacing: 10) {
                ForEach(charges) { charge in card(charge) }
            }
        }
    }

    private func card(_ charge: RecurringCharge) -> some View {
        let increased = charge.priceIncreased == true
        let active = charge.active != false
        let status = increased ? "Price increased" : (active ? "Active" : "Stopped")
        let tone: Tone = increased ? .danger : (active ? .success : .neutral)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                IconBubble(systemName: DBIcon.repeatArrows, tone: tone)
                VStack(alignment: .leading, spacing: 2) {
                    Text(charge.name ?? "").dbBody().fontWeight(.semibold)
                    Text([charge.categoryName, charge.frequencyLabel ?? charge.frequency, charge.accountName]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).dbCaption()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(money.format(charge.lastAmount)).dbAmount().foregroundColor(DB.onSurface)
                    Pill(text: status, tone: tone)
                }
            }
            if let change = charge.priceChange, change != 0 {
                Text(change > 0 ? "▲ \(money.format(abs(change)))" : "▼ \(money.format(abs(change)))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(change > 0 ? DB.error : DB.amountPositive)
            }
            if let annual = charge.annualCost {
                Text("\(money.format(annual)) / year").dbCaption()
            }
            if let last = charge.lastDate { Text("Last charged \(Dates.formatDate(last))").dbCaption() }
            if active, let next = charge.nextExpectedDate { Text("Next expected \(Dates.formatDate(next))").dbCaption() }
            if let transactionId = charge.lastTransactionId {
                Button("Dispute last charge") { app.open(.disputes(transactionId: transactionId)) }
                    .buttonStyle(.dbText)
                    .accessibilityIdentifier("recurring_dispute_\(transactionId)")
            }
        }
        .padding(14)
        .dbCard()
        .accessibilityElement(children: .contain)
    }

    private func load() async {
        await money.refresh()
        switch await Bank.recurring() {
        case .success(let summary):
            state = (summary.charges ?? []).isEmpty ? .empty : .content(summary)
        case .failure(let error):
            if state.content == nil && !error.isSessionExpired { state = .error(error.message) } else { app.report(error) }
        }
    }
}
