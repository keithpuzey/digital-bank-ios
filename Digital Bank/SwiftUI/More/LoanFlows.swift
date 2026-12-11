//
//  LoanFlows.swift
//  Digital Bank
//
//  Legacy loan screens: Loan options, Loan calculator (mock, GBP), About-your-business wizard, Thank you.
//

import SwiftUI

private enum GBP {
    static let full: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = Locale(identifier: "en_GB")
        f.currencyCode = "GBP"
        return f
    }()
    static let whole: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = Locale(identifier: "en_GB")
        f.currencyCode = "GBP"
        f.maximumFractionDigits = 0
        f.minimumFractionDigits = 0
        return f
    }()
    static func string(_ value: Double) -> String { full.string(from: NSNumber(value: value)) ?? "£\(value)" }
    static func wholeString(_ value: Double) -> String { whole.string(from: NSNumber(value: value)) ?? "£\(Int(value))" }
}

// MARK: - Loan options

struct LoanOptionsView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScreenScroll {
            Text("Loan options").font(.system(size: 24, weight: .bold)).foregroundColor(DB.onSurface)
                .accessibilityIdentifier("loan_options_title")
            Text("Choose how you want to proceed with your loan.").dbCaption().padding(.top, 4).padding(.bottom, 16)
            VStack(spacing: 10) {
                HubTile(title: "About your business", subtitle: "Tell us about your business to begin your application.",
                        icon: "building.2", tone: .primary, id: "loan_option_business") { app.open(.businessFlow) }
                HubTile(title: "Loan calculator", subtitle: "Estimate repayments and explore loan options.",
                        icon: "function", tone: .info, id: "loan_option_calculator") { app.open(.loanCalculator) }
            }
        }
        .shellBar("Loan options")
    }
}

// MARK: - Loan calculator

struct LoanCalculatorView: View {
    @EnvironmentObject private var app: AppState

    private let apr = 0.062
    private let capacity = 3257.94
    private let terms = [12, 24, 36, 48, 60]

    @State private var amountText = "35000"
    @State private var amount = 35000.0
    @State private var term = 36

    private var monthly: Double {
        let r = apr / 12
        return amount * (r / (1 - pow(1 + r, -Double(term))))
    }
    private var total: Double { monthly * Double(term) }
    private var interest: Double { total - amount }
    private var headroom: Double { capacity - monthly }

    var body: some View {
        ScreenScroll {
            Text("Configure your loan").font(.system(size: 22, weight: .bold)).foregroundColor(DB.onSurface)
            Text("Adjust the amount and term based on your business needs.").dbCaption().padding(.top, 4).padding(.bottom, 14)

            VStack(alignment: .leading, spacing: 6) {
                Text("Your Quote").dbCaption()
                Text(GBP.wholeString(amount)).font(.system(size: 32, weight: .bold)).foregroundColor(DB.heroText)
                    .accessibilityIdentifier("quoteAmount")
                Text("\(term) months • 6.2% APR • fixed rate").font(.system(size: 12)).foregroundColor(DB.heroTextMuted)
                    .accessibilityIdentifier("quoteMeta")
                HStack(spacing: 16) {
                    quoteStat("Monthly", GBP.string(monthly), "monthlyPayment")
                    quoteStat("Total repayable", GBP.string(total), "totalRepayable")
                    quoteStat("Total interest", GBP.string(interest), "totalInterest")
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(LinearGradient(colors: [DB.navy, DB.navy2], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 12) {
                DBTextField(label: "Loan amount", text: $amountText, placeholder: "35000", prefix: "£",
                            keyboard: .numberPad, id: "amountInput")
                    .onChange(of: amountText) { text in
                        let digits = text.filter { $0.isNumber }
                        if let value = Double(digits) { amount = min(75000, max(10000, value)) }
                    }
                Slider(value: Binding(get: { amount },
                                      set: { amount = ($0 / 100).rounded() * 100; amountText = String(Int(amount)) }),
                       in: 10000...75000)
                    .tint(DB.primary)
                    .accessibilityIdentifier("amountSlider")
                HStack {
                    Text("£10K").dbCaption()
                    Spacer()
                    Text("Your max £75K").dbCaption()
                }
                Text("Loan term").font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
                HStack(spacing: 8) {
                    ForEach(terms, id: \.self) { t in
                        Button { term = t } label: {
                            Text("\(t)m")
                                .font(.system(size: 14, weight: .bold))
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .foregroundColor(term == t ? DB.onPrimaryContainer : DB.onSurface)
                                .background(term == t ? DB.primaryContainer : DB.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(term == t ? DB.primary : DB.outlineStrong, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("term\(t)")
                    }
                }
            }
            .padding(16)
            .dbCard()
            .padding(.top, 14)

            affordability.padding(.top, 14)

            VStack(alignment: .leading, spacing: 8) {
                Text("Locking in your amount").dbTitle()
                Text("Locking this amount means changes to your loan terms may delay your application. Your quote is valid for 7 days; after that, you'll need a new application.")
                    .dbCaption()
                Button("Lock this amount") { app.showToast("Loan locked for 7 days") }
                    .buttonStyle(.dbPrimary)
                    .accessibilityIdentifier("btnLock")
            }
            .padding(16)
            .dbCard()
            .padding(.top, 14)
        }
        .shellBar("Loan calculator")
    }

    private func quoteStat(_ label: String, _ value: String, _ id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 11)).foregroundColor(DB.heroTextMuted)
            Text(value).font(.system(size: 14, weight: .bold)).monospacedDigit().foregroundColor(DB.heroText)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityIdentifier(id)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var affordability: some View {
        let ok = headroom >= 0
        let tone: Tone = ok ? .success : .danger
        let ratio = min(monthly / capacity, 1.25)
        return VStack(alignment: .leading, spacing: 8) {
            Text(ok ? "Within affordable range" : "Outside affordable range")
                .font(.system(size: 15, weight: .bold)).foregroundColor(tone.foreground)
                .accessibilityIdentifier("affordabilityState")
            Text("\(GBP.string(monthly)) / mo").dbBody().accessibilityIdentifier("affordMonthly")
            ProgressBarView(value: min(ratio, 1), tone: tone)
            Text(ok ? "Affordable headroom: \(GBP.string(headroom)) / mo" : "Over by \(GBP.string(abs(headroom))) / mo")
                .dbCaption().accessibilityIdentifier("headroomText")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(tone.background)
        .clipShape(RoundedRectangle(cornerRadius: DB.radiusCard, style: .continuous))
    }
}

// MARK: - About your business

struct BusinessFlowView: View {
    @EnvironmentObject private var app: AppState

    private let progress: [Double] = [12, 22, 44, 62, 80, 100]
    private let turnover = ["£0 – £250K", "£250K – £1M", "£1M – £5M", "£5M+"]
    private let employees = ["0 – 5", "5 – 10", "10 – 50", "50+"]
    private let sources = ["Selling goods", "Providing services", "Invoices", "Online marketplace",
                           "Subscriptions", "Grants", "Investments", "Other"]

    @State private var step = 0
    @State private var website = ""
    @State private var activity = 0
    @State private var staff = 0
    @State private var international = true
    @State private var revenue: Set<String> = ["Selling goods", "Invoices"]

    var body: some View {
        VStack(spacing: 0) {
            ProgressBarView(value: progress[step] / 100, height: 6)
                .padding(.horizontal, DB.screenPadding)
                .padding(.top, 8)
                .accessibilityIdentifier("aboutProgress")
            ScreenScroll {
                switch step {
                case 0: intro
                case 1: websiteStep
                case 2: choice("Business Activity", "What is your expected annual turnover for the next 12 months?", turnover, $activity, "activity")
                case 3: choice("Number of Employees", "How many people does your business employ?", employees, $staff, "emp")
                case 4: intl
                default: revenueStep
                }
                Button("Continue") {
                    hideKeyboard()
                    if step < 5 { step += 1 } else { app.open(.businessThankYou) }
                }
                .buttonStyle(.dbPrimary)
                .padding(.top, 24)
                .accessibilityIdentifier("btnContinueAbout")
            }
        }
        .background(DB.background.ignoresSafeArea())
        .shellBar("About your business")
    }

    private func heading(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 24, weight: .bold)).foregroundColor(DB.onSurface)
            Text(text).font(.system(size: 16)).foregroundColor(DB.onSurfaceVariant)
        }
        .padding(.bottom, 16)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("⌂").font(.system(size: 54)).foregroundColor(DB.primary)
            heading("Tell us about your business", "We ask these questions to understand how you'll use your account.")
            Text("•  Your bank connected").dbBody()
            Text("•  Business Activity   (Up next)").dbBody()
            Text("•  Confirm your plan").dbBody()
        }
    }

    private var websiteStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Company Website", "This could be your business page on a website like Facebook, Instagram, eBay, or LinkedIn.")
            DBTextField(label: "Website URL", text: $website, placeholder: "https://www.examplebusiness.co.uk",
                        keyboard: .URL, capitalization: .never, id: "websiteInput")
        }
    }

    private func choice(_ title: String, _ text: String, _ options: [String], _ selection: Binding<Int>, _ prefix: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            heading(title, text)
            ForEach(Array(options.enumerated()), id: \.offset) { index, label in
                Button { selection.wrappedValue = index } label: {
                    HStack {
                        Text(label).font(.system(size: 18)).foregroundColor(DB.onSurface)
                        Spacer()
                        Image(systemName: selection.wrappedValue == index ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(selection.wrappedValue == index ? DB.primary : DB.outlineStrong)
                    }
                    .padding(16)
                    .background(selection.wrappedValue == index ? DB.primaryContainer : DB.surface)
                    .clipShape(RoundedRectangle(cornerRadius: DB.radiusCard, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: DB.radiusCard, style: .continuous)
                        .stroke(selection.wrappedValue == index ? DB.primary : DB.outline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("\(prefix)\(index)")
            }
        }
    }

    private var intl: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("International Payments", "Does your business send or receive payments from outside the UK?")
            DBSegmented(options: [PickerOption(value: true, title: "Yes"), PickerOption(value: false, title: "No")],
                        selection: $international, idPrefix: "intl")
        }
    }

    private var revenueStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Revenue Sources", "Where does your business' money come from? Select all that apply.")
            ForEach(sources, id: \.self) { source in
                Toggle(source, isOn: Binding(get: { revenue.contains(source) },
                                             set: { if $0 { revenue.insert(source) } else { revenue.remove(source) } }))
                    .tint(DB.primary)
                    .padding(14)
                    .dbCard()
                    .accessibilityIdentifier("rev_\(source.lowercased().replacingOccurrences(of: " ", with: "_"))")
            }
        }
    }
}

// MARK: - Thank you

struct BusinessThankYouView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScreenScroll {
            VStack(spacing: 14) {
                SuccessCard(title: "Thank you",
                            detail: "Your business details have been submitted successfully.\nWe'll review your information and get back to you shortly.")
                Button("Back to home") { app.openTab(.home) }
                    .buttonStyle(.dbPrimary)
                    .accessibilityIdentifier("thankYouDone")
            }
            .padding(.top, 24)
        }
        .shellBar("Thank you")
    }
}
