//
//  Models.swift
//  Digital Bank
//
//  API v1 DTOs. Property names match the JSON contract exactly (same as the Android data classes).
//  All properties are optional: the UI must not crash on a missing field. Money is Decimal (USD).
//

import Foundation

// MARK: - Session / accounts

struct AuthRequest: Encodable {
    let username: String
    let password: String
}

struct AuthResponse: Decodable {
    let authToken: String?
    let tokenType: String?
    let expiresIn: Double?
    let expiresAt: String?
}

struct CurrentUser: Decodable {
    let id: Int?
    let username: String?
}

struct UserProfile: Decodable {
    let id: Int?
    let firstName: String?
    let lastName: String?
    let title: String?
    let gender: String?
    let emailAddress: String?
    let homePhone: String?
    let mobilePhone: String?
    let address: String?
    let locality: String?
    let region: String?
    let postalCode: String?
    let country: String?
}

/// Account summary shape (me/summary, p2p limits, ...). `category` = CHK / SAV / LON.
struct Account: Decodable, Identifiable, Hashable {
    let id: Int?
    let name: String?
    let accountNumber: String?
    let type: String?
    let category: String?
    let ownership: String?
    let balance: Decimal?

    // accountNumber is a number on some endpoints and a string on others.
    enum CodingKeys: String, CodingKey { case id, name, accountNumber, type, category, ownership, balance }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        if let s = try? c.decodeIfPresent(String.self, forKey: .accountNumber) {
            accountNumber = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .accountNumber) {
            accountNumber = String(n)
        } else {
            accountNumber = nil
        }
        type = try c.decodeIfPresent(String.self, forKey: .type)
        category = try c.decodeIfPresent(String.self, forKey: .category)
        ownership = try c.decodeIfPresent(String.self, forKey: .ownership)
        balance = try c.decodeIfPresent(Decimal.self, forKey: .balance)
    }
}

struct TransactionSummary: Decodable, Identifiable, Hashable {
    let id: Int?
    let transactionNumber: String?
    let description: String?
    let amount: Decimal?
    let runningBalance: Decimal?
    let transactionDate: String?
    let accountId: Int?
    let accountName: String?
    let typeCode: String?
    let categoryCode: String?
    let categoryName: String?

    enum CodingKeys: String, CodingKey {
        case id, transactionNumber, description, amount, runningBalance, transactionDate
        case accountId, accountName, typeCode, categoryCode, categoryName
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id)
        if let s = try? c.decodeIfPresent(String.self, forKey: .transactionNumber) {
            transactionNumber = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .transactionNumber) {
            transactionNumber = String(n)
        } else {
            transactionNumber = nil
        }
        description = try c.decodeIfPresent(String.self, forKey: .description)
        amount = try c.decodeIfPresent(Decimal.self, forKey: .amount)
        runningBalance = try c.decodeIfPresent(Decimal.self, forKey: .runningBalance)
        transactionDate = try c.decodeIfPresent(String.self, forKey: .transactionDate)
        accountId = try c.decodeIfPresent(Int.self, forKey: .accountId)
        accountName = try c.decodeIfPresent(String.self, forKey: .accountName)
        typeCode = try c.decodeIfPresent(String.self, forKey: .typeCode)
        categoryCode = try c.decodeIfPresent(String.self, forKey: .categoryCode)
        categoryName = try c.decodeIfPresent(String.self, forKey: .categoryName)
    }
}

struct MeSummary: Decodable {
    let firstName: String?
    let totalBalance: Decimal?
    let accounts: [Account]?
    let unreadNotifications: Int?
    let displayCurrency: String?
    let recentTransactions: [TransactionSummary]?
}

struct Currency: Decodable {
    let code: String?
    let symbol: String?
    let label: String?
    let flag: String?
    let decimals: Int?
    let unitsPerUsd: Decimal?
}

struct CurrencyCode: Codable {
    let code: String?
}

struct TransferBody: Encodable {
    let toAccountId: Int
    let amount: Decimal
}

/// Legacy account list (GET api/v1/user/account) used by the Accounts tab and Deposit / Withdraw.
struct UserAccount: Decodable, Identifiable, Hashable {
    struct NamedType: Decodable, Hashable {
        let id: Int?
        let code: String?
        let name: String?
        let category: String?
    }

    let id: Int?
    let name: String?
    let accountNumber: String?
    let currentBalance: Decimal?
    let accountType: NamedType?

    enum CodingKeys: String, CodingKey { case id, name, accountNumber, currentBalance, accountType }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        if let s = try? c.decodeIfPresent(String.self, forKey: .accountNumber) {
            accountNumber = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .accountNumber) {
            accountNumber = String(n)
        } else {
            accountNumber = nil
        }
        currentBalance = try c.decodeIfPresent(Decimal.self, forKey: .currentBalance)
        accountType = try c.decodeIfPresent(NamedType.self, forKey: .accountType)
    }
}

/// Legacy transaction (GET api/v1/account/{id}/transaction).
struct AccountTransaction: Decodable, Identifiable, Hashable {
    let id: Int?
    let description: String?
    let amount: Decimal?
    let runningBalance: Decimal?
    let transactionDate: String?
}

struct DepositRequest: Encodable {
    let amount: Decimal
    let toAccountId: Int
    let description: String
    let transactionTypeCode: String
}

struct RegistrationRequest: Encodable {
    let title: String
    let firstName: String
    let lastName: String
    let gender: String
    let dob: String
    let ssn: String
    let emailAddress: String
    let password: String
    let address: String
    let locality: String
    let region: String
    let postalCode: String
    let country: String
    let homePhone: String
    let mobilePhone: String
    let workPhone: String
}

struct RegisterResult: Decodable {
    let id: Int?
    let username: String?
}

// MARK: - Send Money (P2P)

struct P2pLimits: Decodable {
    let perPayment: Decimal?
    let dailyLimit: Decimal?
    let remainingToday: Decimal?
    let fundingAccounts: [Account]?
}

struct P2pRequest: Encodable {
    let fromAccountId: Int
    let recipient: String
    let amount: Decimal
    let memo: String?
}

struct P2pPreview: Decodable {
    let fromAccount: Account?
    let recipientName: String?
    let amount: Decimal?
    let memo: String?
    let remainingTodayAfter: Decimal?
}

/// direction = SENT / RECEIVED.
struct P2pPayment: Decodable, Identifiable, Hashable {
    let reference: String?
    let direction: String?
    let counterpartyName: String?
    let amount: Decimal?
    let memo: String?
    let accountId: Int?
    let createdDate: String?
    let status: String?

    var id: String { reference ?? UUID().uuidString }
}

// MARK: - Bill Pay

struct Payee: Decodable, Identifiable, Hashable {
    let id: Int?
    let name: String?
    let accountReference: String?
    let maskedReference: String?
    let categoryCode: String?
}

struct PayeeRequest: Encodable {
    let name: String
    let accountReference: String
    let categoryCode: String?
}

/// frequency = ONCE/WEEKLY/BIWEEKLY/MONTHLY; status = ACTIVE/COMPLETED/FAILED/CANCELLED.
struct ScheduledPayment: Decodable, Identifiable, Hashable {
    let id: Int?
    let payeeId: Int?
    let payeeName: String?
    let fromAccountId: Int?
    let fromAccountName: String?
    let amount: Decimal?
    let frequency: String?
    let frequencyLabel: String?
    let nextPaymentDate: String?
    let lastPaymentDate: String?
    let paymentsMade: Int?
    let status: String?
    let lastResult: String?
    let memo: String?
}

struct ScheduledPaymentRequest: Encodable {
    let payeeId: Int
    let fromAccountId: Int
    let amount: Decimal
    let paymentDate: String
    let frequency: String
    let memo: String?
}

/// status = PAID/FAILED.
struct BillPaymentHistory: Decodable, Identifiable, Hashable {
    let id: Int?
    let payeeName: String?
    let amount: Decimal?
    let paymentDate: String?
    let status: String?
    let message: String?
    let transactionNumber: String?

    enum CodingKeys: String, CodingKey { case id, payeeName, amount, paymentDate, status, message, transactionNumber }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id)
        payeeName = try c.decodeIfPresent(String.self, forKey: .payeeName)
        amount = try c.decodeIfPresent(Decimal.self, forKey: .amount)
        paymentDate = try c.decodeIfPresent(String.self, forKey: .paymentDate)
        status = try c.decodeIfPresent(String.self, forKey: .status)
        message = try c.decodeIfPresent(String.self, forKey: .message)
        if let s = try? c.decodeIfPresent(String.self, forKey: .transactionNumber) {
            transactionNumber = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .transactionNumber) {
            transactionNumber = String(n)
        } else {
            transactionNumber = nil
        }
    }
}

struct BillPaySummary: Decodable {
    let activeCount: Int?
    let dueNext30Days: Decimal?
    let paidThisMonth: Decimal?
}

// MARK: - Savings goals

/// status = ACTIVE/COMPLETED.
struct Goal: Decodable, Identifiable, Hashable {
    let id: Int?
    let name: String?
    let icon: String?
    let iconLabel: String?
    let targetAmount: Decimal?
    let savedAmount: Decimal?
    let percent: Decimal?
    let remaining: Decimal?
    let targetDate: String?
    let daysRemaining: Int?
    let monthlyNeeded: Decimal?
    let overdue: Bool?
    let status: String?
    let accountId: Int?
    let accountName: String?
}

struct GoalRequest: Encodable {
    let name: String
    let icon: String
    let targetAmount: Decimal
    let targetDate: String?
    let savingsAccountId: Int
}

struct GoalMoveRequest: Encodable {
    let checkingAccountId: Int
    let amount: Decimal
}

struct GoalContributionResult: Decodable {
    let goal: Goal?
    let justCompleted: Bool?
}

// MARK: - Budgets & insights

struct Insights: Decodable {
    let month: String?
    let monthLabel: String?
    let totalSpent: Decimal?
    let totalIncome: Decimal?
    let netCashFlow: Decimal?
    let transactionCount: Int?
    let budgets: [Budget]?
    let spendingByCategory: [CategorySpend]?
    let topMerchants: [MerchantSpend]?
    let trend: [TrendPoint]?
}

/// status = OK/WARNING/OVER.
struct Budget: Decodable, Identifiable, Hashable {
    let id: Int?
    let categoryCode: String?
    let categoryName: String?
    let limit: Decimal?
    let spent: Decimal?
    let remaining: Decimal?
    let overBy: Decimal?
    let percent: Decimal?
    let status: String?
}

struct CategorySpend: Decodable, Identifiable, Hashable {
    let code: String?
    let name: String?
    let amount: Decimal?
    let count: Int?
    var id: String { code ?? name ?? UUID().uuidString }
}

struct MerchantSpend: Decodable, Identifiable, Hashable {
    let name: String?
    let amount: Decimal?
    let count: Int?
    var id: String { name ?? UUID().uuidString }
}

struct TrendPoint: Decodable, Identifiable, Hashable {
    let month: String?
    let label: String?
    let spending: Decimal?
    let income: Decimal?
    var id: String { month ?? label ?? UUID().uuidString }
}

struct BudgetCategory: Decodable, Identifiable, Hashable {
    let code: String?
    let name: String?
    var id: String { code ?? UUID().uuidString }
}

struct BudgetLimitRequest: Encodable {
    let monthlyLimit: Decimal
}

struct BudgetSaveResult: Decodable {
    let categoryCode: String?
    let monthlyLimit: Decimal?
    let created: Bool?
}

struct RecurringSummary: Decodable {
    let activeCount: Int?
    let priceIncreaseCount: Int?
    let monthlyTotal: Decimal?
    let annualTotal: Decimal?
    let charges: [RecurringCharge]?
}

/// frequency = WEEKLY/BIWEEKLY/MONTHLY/QUARTERLY; nextExpectedDate is null when stopped.
struct RecurringCharge: Decodable, Identifiable, Hashable {
    let name: String?
    let categoryName: String?
    let accountName: String?
    let frequency: String?
    let frequencyLabel: String?
    let occurrences: Int?
    let lastAmount: Decimal?
    let averageAmount: Decimal?
    let priceChange: Decimal?
    let priceIncreased: Bool?
    let firstDate: String?
    let lastDate: String?
    let nextExpectedDate: String?
    let active: Bool?
    let monthlyCost: Decimal?
    let annualCost: Decimal?
    let lastTransactionId: Int?

    var id: String { "\(name ?? "")|\(accountName ?? "")|\(lastTransactionId ?? 0)" }
}

// MARK: - Statements

struct Statement: Decodable {
    let accountId: Int?
    let accountName: String?
    let maskedAccountNumber: String?
    let from: String?
    let to: String?
    let periodLabel: String?
    let openingBalance: Decimal?
    let totalCredits: Decimal?
    let totalDebits: Decimal?
    let closingBalance: Decimal?
    let creditCount: Int?
    let debitCount: Int?
    let transactions: [StatementLine]?
}

struct StatementLine: Decodable, Identifiable, Hashable {
    let date: String?
    let transactionNumber: String?
    let description: String?
    let type: String?
    let category: String?
    let amount: Decimal?
    let balance: Decimal?

    var id: String { "\(transactionNumber ?? "")|\(date ?? "")|\(description ?? "")|\(amount.map { "\($0)" } ?? "")" }

    enum CodingKeys: String, CodingKey { case date, transactionNumber, description, type, category, amount, balance }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decodeIfPresent(String.self, forKey: .date)
        if let s = try? c.decodeIfPresent(String.self, forKey: .transactionNumber) {
            transactionNumber = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .transactionNumber) {
            transactionNumber = String(n)
        } else {
            transactionNumber = nil
        }
        description = try c.decodeIfPresent(String.self, forKey: .description)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        category = try c.decodeIfPresent(String.self, forKey: .category)
        amount = try c.decodeIfPresent(Decimal.self, forKey: .amount)
        balance = try c.decodeIfPresent(Decimal.self, forKey: .balance)
    }
}

// MARK: - Cards

/// status = ACTIVE/FROZEN/REPLACED/CANCELLED. Full card numbers are never returned.
struct Card: Decodable, Identifiable, Hashable {
    let id: Int?
    let accountId: Int?
    let accountName: String?
    let maskedNumber: String?
    let lastFour: String?
    let network: String?
    let cardholderName: String?
    let expiry: String?
    let status: String?
    let onlineEnabled: Bool?
    let internationalEnabled: Bool?
    let atmEnabled: Bool?
    let contactlessEnabled: Bool?
    let dailySpendLimit: Decimal?
    let dailyAtmLimit: Decimal?
}

struct CardControlsRequest: Encodable {
    var online: Bool?
    var international: Bool?
    var atm: Bool?
    var contactless: Bool?
}

struct CardLimitsRequest: Encodable {
    var dailySpendLimit: Decimal?
    var dailyAtmLimit: Decimal?
}

// MARK: - Loans

struct LoanProductsResponse: Decodable {
    let products: [LoanProduct]?
    let employmentStatuses: [String: String]?
}

/// code = PLN/AUT/MRG.
struct LoanProduct: Decodable, Identifiable, Hashable {
    let code: String?
    let name: String?
    let tagline: String?
    let rate: Decimal?
    let minAmount: Decimal?
    let maxAmount: Decimal?
    let minTerm: Int?
    let maxTerm: Int?
    let defaultAmount: Decimal?
    let defaultTerm: Int?
    var id: String { code ?? name ?? UUID().uuidString }
}

struct LoanQuoteRequest: Encodable {
    let productCode: String
    let amount: Decimal
    let termMonths: Int
}

struct LoanQuote: Decodable {
    let productCode: String?
    let rate: Decimal?
    let amount: Decimal?
    let termMonths: Int?
    let monthlyPayment: Decimal?
    let totalPaid: Decimal?
    let totalInterest: Decimal?
    let schedule: [LoanScheduleLine]?
}

struct LoanScheduleLine: Decodable, Identifiable, Hashable {
    let month: Int?
    let payment: Decimal?
    let principal: Decimal?
    let interest: Decimal?
    let balance: Decimal?
    var id: Int { month ?? 0 }
}

struct LoanApplicationRequest: Encodable {
    let productCode: String
    let amount: Decimal
    let termMonths: Int
    let annualIncome: Decimal
    let monthlyDebts: Decimal
    let employmentStatus: String
    let depositAccountId: Int
    let purpose: String?
}

/// status = FUNDED/PENDING_REVIEW/DECLINED.
struct LoanApplication: Decodable, Identifiable, Hashable {
    let id: Int?
    let productCode: String?
    let productName: String?
    let amount: Decimal?
    let termMonths: Int?
    let rate: Decimal?
    let monthlyPayment: Decimal?
    let status: String?
    let statusLabel: String?
    let dti: Decimal?
    let decisionReason: String?
    let createdDate: String?
    let decidedDate: String?
    let loanAccountId: Int?
}

struct LoanAccount: Decodable, Identifiable, Hashable {
    let id: Int?
    let name: String?
    let accountNumber: String?
    let type: String?
    let balance: Decimal?
    let originalAmount: Decimal?
    let rate: Decimal?
    let monthlyDue: Decimal?
    let percentPaid: Decimal?
    let dateOpened: String?

    enum CodingKeys: String, CodingKey {
        case id, name, accountNumber, type, balance, originalAmount, rate, monthlyDue, percentPaid, dateOpened
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        if let s = try? c.decodeIfPresent(String.self, forKey: .accountNumber) {
            accountNumber = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .accountNumber) {
            accountNumber = String(n)
        } else {
            accountNumber = nil
        }
        type = try c.decodeIfPresent(String.self, forKey: .type)
        balance = try c.decodeIfPresent(Decimal.self, forKey: .balance)
        originalAmount = try c.decodeIfPresent(Decimal.self, forKey: .originalAmount)
        rate = try c.decodeIfPresent(Decimal.self, forKey: .rate)
        monthlyDue = try c.decodeIfPresent(Decimal.self, forKey: .monthlyDue)
        percentPaid = try c.decodeIfPresent(Decimal.self, forKey: .percentPaid)
        dateOpened = try c.decodeIfPresent(String.self, forKey: .dateOpened)
    }
}

/// Either `amount` or `preset` (MONTHLY / PAYOFF).
struct LoanPaymentRequest: Encodable {
    let fromAccountId: Int
    let amount: Decimal?
    let preset: String?
}

struct LoanPaymentResult: Decodable {
    let message: String?
    let loan: LoanAccount?
}

// MARK: - Notifications

/// tone = primary/success/warning/danger/info; link is a web path (see NotificationLinks).
struct AppNotification: Decodable, Identifiable, Hashable {
    let id: Int?
    let type: String?
    let typeLabel: String?
    let tone: String?
    let content: String?
    let link: String?
    var read: Bool?
    let timestamp: String?
}

struct UnreadCount: Decodable {
    let unread: Int?
}

struct UpdatedCount: Decodable {
    let updated: Int?
}

// MARK: - Disputes

/// status = SUBMITTED/REFUNDED/REJECTED/WITHDRAWN.
struct Dispute: Decodable, Identifiable, Hashable {
    let id: Int?
    let transactionId: Int?
    let transactionNumber: String?
    let transactionDescription: String?
    let transactionDate: String?
    let accountId: Int?
    let accountName: String?
    let amount: Decimal?
    let reason: String?
    let reasonLabel: String?
    let details: String?
    let status: String?
    let statusLabel: String?
    let resolutionNote: String?
    let refundTransactionNumber: String?
    let createdDate: String?
    let resolvedDate: String?

    enum CodingKeys: String, CodingKey {
        case id, transactionId, transactionNumber, transactionDescription, transactionDate, accountId, accountName
        case amount, reason, reasonLabel, details, status, statusLabel, resolutionNote, refundTransactionNumber
        case createdDate, resolvedDate
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id)
        transactionId = try c.decodeIfPresent(Int.self, forKey: .transactionId)
        if let s = try? c.decodeIfPresent(String.self, forKey: .transactionNumber) {
            transactionNumber = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .transactionNumber) {
            transactionNumber = String(n)
        } else {
            transactionNumber = nil
        }
        transactionDescription = try c.decodeIfPresent(String.self, forKey: .transactionDescription)
        transactionDate = try c.decodeIfPresent(String.self, forKey: .transactionDate)
        accountId = try c.decodeIfPresent(Int.self, forKey: .accountId)
        accountName = try c.decodeIfPresent(String.self, forKey: .accountName)
        amount = try c.decodeIfPresent(Decimal.self, forKey: .amount)
        reason = try c.decodeIfPresent(String.self, forKey: .reason)
        reasonLabel = try c.decodeIfPresent(String.self, forKey: .reasonLabel)
        details = try c.decodeIfPresent(String.self, forKey: .details)
        status = try c.decodeIfPresent(String.self, forKey: .status)
        statusLabel = try c.decodeIfPresent(String.self, forKey: .statusLabel)
        resolutionNote = try c.decodeIfPresent(String.self, forKey: .resolutionNote)
        if let s = try? c.decodeIfPresent(String.self, forKey: .refundTransactionNumber) {
            refundTransactionNumber = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .refundTransactionNumber) {
            refundTransactionNumber = String(n)
        } else {
            refundTransactionNumber = nil
        }
        createdDate = try c.decodeIfPresent(String.self, forKey: .createdDate)
        resolvedDate = try c.decodeIfPresent(String.self, forKey: .resolvedDate)
    }
}

struct DisputeRequest: Encodable {
    let transactionId: Int
    let reason: String
    let details: String?
}
