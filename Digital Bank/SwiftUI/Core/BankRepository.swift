//
//  BankRepository.swift
//  Digital Bank
//
//  One function per API v1 endpoint (mirrors the Android BankApi / BankRepository).
//  Money-moving calls take an Idempotency-Key: create ONE key per user action
//  (APIClient.newIdempotencyKey()) and reuse it if the user retries.
//

import Foundation

enum Bank {

    private static var api: APIClient { APIClient.shared }

    private static func q(_ name: String, _ value: String?) -> URLQueryItem {
        URLQueryItem(name: name, value: value)
    }

    // MARK: Session

    static func login(username: String, password: String) async -> ApiResult<AuthResponse> {
        await api.call("POST", "api/v1/auth", body: api.json(AuthRequest(username: username, password: password)),
                       fallback: "Error. Login Failed")
    }

    static func currentUser() async -> ApiResult<CurrentUser> {
        await api.call("GET", "api/v1/user", fallback: "Failed to retrieve user details")
    }

    static func profile() async -> ApiResult<UserProfile> {
        await api.call("GET", "api/v1/user/profile", fallback: "Failed to retrieve user profile")
    }

    static func register(_ request: RegistrationRequest) async -> ApiResult<RegisterResult> {
        await api.call("POST", "api/v1/register", body: api.json(request), fallback: "Registration failed")
    }

    static func meSummary() async -> ApiResult<MeSummary> {
        await api.call("GET", "api/v1/me/summary", fallback: "Unable to load your accounts.")
    }

    /// Rebuilds the demo data set for the current user (or for the user of `authorization`, "Bearer <token>").
    static func createDemoData(authorization: String? = nil) async -> ApiResult<Void> {
        await api.callVoid("POST", "api/v1/user/data/create", authorization: authorization, fallback: "Data creation failed")
    }

    static func deleteMyData() async -> ApiResult<Void> {
        await api.callVoid("POST", "api/v1/user/data/delete", fallback: "Unable to delete your data.")
    }

    // MARK: Accounts (legacy endpoints)

    static func userAccounts() async -> ApiResult<[UserAccount]> {
        await api.call("GET", "api/v1/user/account", fallback: "Failed to retrieve user accounts")
    }

    static func accountTransactions(accountId: Int) async -> ApiResult<[AccountTransaction]> {
        await api.call("GET", "api/v1/account/\(accountId)/transaction", fallback: "Failed to retrieve transactions")
    }

    /// Deposit (CREDIT) or withdrawal (DEBIT) on the caller's own account.
    static func postTransaction(accountId: Int, credit: Bool, amount: Decimal, description: String) async -> ApiResult<Void> {
        let body = DepositRequest(amount: amount, toAccountId: accountId, description: description,
                                  transactionTypeCode: credit ? "RFD" : "DBT")
        return await api.callVoid("POST", "api/v1/account/\(accountId)/transaction",
                                  query: [q("action", credit ? "CREDIT" : "DEBIT")],
                                  body: api.json(body), idempotencyKey: APIClient.newIdempotencyKey(),
                                  fallback: "Update failed")
    }

    static func transfer(fromAccountId: Int, toAccountId: Int, amount: Decimal, key: String) async -> ApiResult<Void> {
        await api.callVoid("POST", "api/v1/account/\(fromAccountId)/transfer",
                           body: api.json(TransferBody(toAccountId: toAccountId, amount: amount)),
                           idempotencyKey: key, fallback: "Transfer failed")
    }

    // MARK: Currency

    static func currencies() async -> ApiResult<[Currency]> {
        await api.call("GET", "api/v1/currencies", fallback: "Unable to load currencies. Please try again.")
    }

    static func userCurrency() async -> ApiResult<CurrencyCode> {
        await api.call("GET", "api/v1/user/currency")
    }

    static func setUserCurrency(_ code: String) async -> ApiResult<CurrencyCode> {
        await api.call("PUT", "api/v1/user/currency", body: api.json(CurrencyCode(code: code)),
                       fallback: "Unable to change the display currency.")
    }

    // MARK: Send Money (P2P)

    static func p2pLimits() async -> ApiResult<P2pLimits> {
        await api.call("GET", "api/v1/p2p/limits", fallback: "Unable to load your limits.")
    }

    static func p2pPreview(_ request: P2pRequest) async -> ApiResult<P2pPreview> {
        await api.call("POST", "api/v1/p2p/preview", body: api.json(request), fallback: "Unable to review this payment.")
    }

    static func p2pSend(_ request: P2pRequest, key: String) async -> ApiResult<P2pPayment> {
        await api.call("POST", "api/v1/p2p", body: api.json(request), idempotencyKey: key,
                       fallback: "The payment could not be sent.")
    }

    static func p2pHistory() async -> ApiResult<[P2pPayment]> {
        await api.call("GET", "api/v1/p2p", fallback: "Unable to load your payments.")
    }

    // MARK: Bill Pay

    static func payees() async -> ApiResult<[Payee]> {
        await api.call("GET", "api/v1/billpay/payees", fallback: "Unable to load payees.")
    }

    static func addPayee(_ request: PayeeRequest) async -> ApiResult<Payee> {
        await api.call("POST", "api/v1/billpay/payees", body: api.json(request), fallback: "Unable to add the payee.")
    }

    static func deletePayee(id: Int) async -> ApiResult<Void> {
        await api.callVoid("DELETE", "api/v1/billpay/payees/\(id)", fallback: "Unable to delete the payee.")
    }

    static func scheduledPayments() async -> ApiResult<[ScheduledPayment]> {
        await api.call("GET", "api/v1/billpay/payments", fallback: "Unable to load scheduled payments.")
    }

    static func schedulePayment(_ request: ScheduledPaymentRequest, key: String) async -> ApiResult<ScheduledPayment> {
        await api.call("POST", "api/v1/billpay/payments", body: api.json(request), idempotencyKey: key,
                       fallback: "Unable to schedule the payment.")
    }

    static func cancelPayment(id: Int) async -> ApiResult<ScheduledPayment> {
        await api.call("POST", "api/v1/billpay/payments/\(id)/cancel", fallback: "Unable to cancel the payment.")
    }

    static func billPayHistory() async -> ApiResult<[BillPaymentHistory]> {
        await api.call("GET", "api/v1/billpay/history", fallback: "Unable to load bill payment history.")
    }

    static func billPaySummary() async -> ApiResult<BillPaySummary> {
        await api.call("GET", "api/v1/billpay/summary", fallback: "Unable to load the bill pay summary.")
    }

    // MARK: Savings goals

    static func goals() async -> ApiResult<[Goal]> {
        await api.call("GET", "api/v1/goals", fallback: "Unable to load your goals.")
    }

    static func createGoal(_ request: GoalRequest) async -> ApiResult<Goal> {
        await api.call("POST", "api/v1/goals", body: api.json(request), fallback: "Unable to create the goal.")
    }

    static func goalIcons() async -> ApiResult<[String: String]> {
        await api.call("GET", "api/v1/goals/icons", fallback: "Unable to load goal categories.")
    }

    static func contribute(goalId: Int, request: GoalMoveRequest, key: String) async -> ApiResult<GoalContributionResult> {
        await api.call("POST", "api/v1/goals/\(goalId)/contribute", body: api.json(request), idempotencyKey: key,
                       fallback: "Unable to add money to the goal.")
    }

    static func withdraw(goalId: Int, request: GoalMoveRequest, key: String) async -> ApiResult<Goal> {
        await api.call("POST", "api/v1/goals/\(goalId)/withdraw", body: api.json(request), idempotencyKey: key,
                       fallback: "Unable to withdraw from the goal.")
    }

    static func deleteGoal(id: Int) async -> ApiResult<Void> {
        await api.callVoid("DELETE", "api/v1/goals/\(id)", fallback: "Unable to delete the goal.")
    }

    // MARK: Budgets & insights

    static func insights(month: String?) async -> ApiResult<Insights> {
        await api.call("GET", "api/v1/insights", query: [q("month", month)], fallback: "Unable to load your insights.")
    }

    static func insightMonths() async -> ApiResult<[String]> {
        await api.call("GET", "api/v1/insights/months", fallback: "Unable to load months.")
    }

    static func budgetCategories() async -> ApiResult<[BudgetCategory]> {
        await api.call("GET", "api/v1/budgets/categories", fallback: "Unable to load categories.")
    }

    static func setBudget(categoryCode: String, limit: Decimal) async -> ApiResult<BudgetSaveResult> {
        await api.call("PUT", "api/v1/budgets/\(categoryCode)", body: api.json(BudgetLimitRequest(monthlyLimit: limit)),
                       fallback: "Unable to save the budget.")
    }

    static func deleteBudget(id: Int) async -> ApiResult<Void> {
        await api.callVoid("DELETE", "api/v1/budgets/\(id)", fallback: "Unable to delete the budget.")
    }

    static func recurring() async -> ApiResult<RecurringSummary> {
        await api.call("GET", "api/v1/recurring", fallback: "Unable to load recurring charges.")
    }

    // MARK: Statements

    static func statementMonths() async -> ApiResult<[String]> {
        await api.call("GET", "api/v1/statements/months", fallback: "Unable to load statement months.")
    }

    static func statement(accountId: Int, month: String?, from: String?, to: String?) async -> ApiResult<Statement> {
        await api.call("GET", "api/v1/account/\(accountId)/statement",
                       query: [q("month", month), q("from", from), q("to", to)],
                       fallback: "Unable to load the statement.")
    }

    static func statementCsv(accountId: Int, month: String?, from: String?, to: String?) async -> ApiResult<Data> {
        await api.callData("GET", "api/v1/account/\(accountId)/statement",
                           query: [q("month", month), q("from", from), q("to", to)],
                           accept: "text/csv", fallback: "Couldn't download the statement.")
    }

    // MARK: Cards

    static func cards() async -> ApiResult<[Card]> {
        await api.call("GET", "api/v1/cards", fallback: "Unable to load your cards.")
    }

    static func freezeCard(id: Int) async -> ApiResult<Card> {
        await api.call("POST", "api/v1/cards/\(id)/freeze", fallback: "Unable to freeze the card.")
    }

    static func unfreezeCard(id: Int) async -> ApiResult<Card> {
        await api.call("POST", "api/v1/cards/\(id)/unfreeze", fallback: "Unable to unfreeze the card.")
    }

    static func setCardControls(id: Int, _ request: CardControlsRequest) async -> ApiResult<Card> {
        await api.call("PUT", "api/v1/cards/\(id)/controls", body: api.json(request), fallback: "Unable to update the card.")
    }

    static func setCardLimits(id: Int, _ request: CardLimitsRequest) async -> ApiResult<Card> {
        await api.call("PUT", "api/v1/cards/\(id)/limits", body: api.json(request), fallback: "Unable to save the limits.")
    }

    static func replaceCard(id: Int) async -> ApiResult<Card> {
        await api.call("POST", "api/v1/cards/\(id)/replace", fallback: "Unable to replace the card.")
    }

    // MARK: Loans

    static func loanProducts() async -> ApiResult<LoanProductsResponse> {
        await api.call("GET", "api/v1/loans/products", fallback: "Unable to load loan products.")
    }

    static func loanQuote(_ request: LoanQuoteRequest) async -> ApiResult<LoanQuote> {
        await api.call("POST", "api/v1/loans/quote", body: api.json(request), fallback: "Unable to calculate your estimate.")
    }

    static func applyForLoan(_ request: LoanApplicationRequest) async -> ApiResult<LoanApplication> {
        await api.call("POST", "api/v1/loans/applications", body: api.json(request), fallback: "Unable to submit your application.")
    }

    static func loanApplications() async -> ApiResult<[LoanApplication]> {
        await api.call("GET", "api/v1/loans/applications", fallback: "Unable to load applications.")
    }

    static func loanApplication(id: Int) async -> ApiResult<LoanApplication> {
        await api.call("GET", "api/v1/loans/applications/\(id)", fallback: "Unable to load the application.")
    }

    static func loans() async -> ApiResult<[LoanAccount]> {
        await api.call("GET", "api/v1/loans", fallback: "Unable to load your loans.")
    }

    static func payLoan(id: Int, request: LoanPaymentRequest, key: String) async -> ApiResult<LoanPaymentResult> {
        await api.call("POST", "api/v1/loans/\(id)/payments", body: api.json(request), idempotencyKey: key,
                       fallback: "Unable to make the payment.")
    }

    // MARK: Notifications

    static func notifications() async -> ApiResult<[AppNotification]> {
        await api.call("GET", "api/v1/notifications", fallback: "Unable to load notifications.")
    }

    static func unreadNotificationCount() async -> ApiResult<UnreadCount> {
        await api.call("GET", "api/v1/notifications/count")
    }

    static func markNotification(id: Int, read: Bool) async -> ApiResult<Void> {
        await api.callVoid("POST", "api/v1/notifications/\(id)/read", query: [q("read", read ? "true" : "false")],
                           fallback: "Unable to update the notification.")
    }

    static func markAllNotificationsRead() async -> ApiResult<UpdatedCount> {
        await api.call("POST", "api/v1/notifications/read-all", fallback: "Unable to update notifications.")
    }

    static func deleteNotification(id: Int) async -> ApiResult<Void> {
        await api.callVoid("DELETE", "api/v1/notifications/\(id)", fallback: "Unable to delete the notification.")
    }

    // MARK: Disputes

    static func disputes() async -> ApiResult<[Dispute]> {
        await api.call("GET", "api/v1/disputes", fallback: "Unable to load disputes.")
    }

    static func disputeEligible() async -> ApiResult<[TransactionSummary]> {
        await api.call("GET", "api/v1/disputes/eligible", fallback: "Unable to load transactions.")
    }

    static func disputeReasons() async -> ApiResult<[String: String]> {
        await api.call("GET", "api/v1/disputes/reasons", fallback: "Unable to load dispute reasons.")
    }

    static func createDispute(_ request: DisputeRequest) async -> ApiResult<Dispute> {
        await api.call("POST", "api/v1/disputes", body: api.json(request), fallback: "Unable to submit the dispute.")
    }

    static func withdrawDispute(id: Int) async -> ApiResult<Dispute> {
        await api.call("POST", "api/v1/disputes/\(id)/withdraw", fallback: "Unable to withdraw the dispute.")
    }
}

extension Array where Element == Account {
    func ofCategory(_ category: String) -> [Account] {
        filter { $0.category?.uppercased() == category.uppercased() }
    }
}
