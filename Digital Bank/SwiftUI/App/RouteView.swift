//
//  RouteView.swift
//  Digital Bank
//
//  Route -> screen mapping (Android Nav.fragmentFor).
//

import SwiftUI

struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .sendMoney: SendMoneyView(startOnHistory: false)
        case .sendMoneyHistory: SendMoneyView(startOnHistory: true)
        case .billPay: BillPayView()
        case .transfer: TransferBetweenAccountsView()
        case .depositWithdraw: DepositWithdrawView()
        case .goals: GoalsView()
        case .budgets: BudgetsView()
        case .recurring: RecurringView()
        case .statements: StatementsView()
        case .financialDashboard: FinancialDashboardView()
        case .cards: CardsView()
        case .loans: LoansView()
        case .disputes(let transactionId): DisputesView(preselectTransactionId: transactionId)
        case .notifications: NotificationsView()
        case .settings: SettingsView()
        case .about: AboutView()
        case .serverUrls: ServerUrlsView()
        case .pinSetup: PinSetupView()
        case .loanPayment(let loan): LoanPaymentView(loan: loan)
        case .loanApplicationDetail(let application): LoanApplicationDetailView(application: application)
        case .loanOptions: LoanOptionsView()
        case .loanCalculator: LoanCalculatorView()
        case .businessFlow: BusinessFlowView()
        case .businessThankYou: BusinessThankYouView()
        }
    }
}
