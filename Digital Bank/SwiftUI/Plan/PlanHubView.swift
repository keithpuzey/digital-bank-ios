//
//  PlanHubView.swift
//  Digital Bank
//
//  Plan tab hub.
//

import SwiftUI

struct PlanHubView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScreenScroll {
            Text("Plan ahead, track spending and download statements.")
                .dbCaption()
                .padding(.bottom, 12)
                .accessibilityIdentifier("plan_intro")
            VStack(spacing: 10) {
                HubTile(title: "Goals", subtitle: "Save toward what matters",
                        icon: DBIcon.flag, tone: .success, id: "plan_tile_goals") { app.open(.goals) }
                HubTile(title: "Budgets", subtitle: "Monthly limits and spending insights",
                        icon: DBIcon.plan, tone: .info, id: "plan_tile_budgets") { app.open(.budgets) }
                HubTile(title: "Recurring", subtitle: "Subscriptions and regular bills",
                        icon: DBIcon.repeatArrows, tone: .warning, id: "plan_tile_recurring") { app.open(.recurring) }
                HubTile(title: "Statements", subtitle: "View and download account statements",
                        icon: DBIcon.statement, tone: .primary, id: "plan_tile_statements") { app.open(.statements) }
                HubTile(title: "Financial dashboard", subtitle: "Your finances at a glance",
                        icon: DBIcon.chart, tone: .neutral, id: "plan_tile_dashboard") { app.open(.financialDashboard) }
            }
        }
        .shellBar("Plan")
    }
}
