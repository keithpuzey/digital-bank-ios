//
//  Components.swift
//  Digital Bank
//
//  Shared building blocks (the SwiftUI counterparts of the Android component_* layouts).
//

import SwiftUI
import UIKit

// MARK: - Load state

enum LoadState<T> {
    case loading
    case content(T)
    case empty
    case error(String)

    var content: T? {
        if case .content(let value) = self { return value }
        return nil
    }

    var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }
}

struct EmptySpec {
    var title: String = "Nothing here yet"
    var text: String? = "When there is something to show, you'll find it here."
    var icon: String = DBIcon.inbox
}

/// Loading / empty / error / content switch (Android StateView).
struct StateView<T, Content: View>: View {
    let state: LoadState<T>
    var empty: EmptySpec = EmptySpec()
    var onRetry: (() -> Void)?
    @ViewBuilder var content: (T) -> Content

    var body: some View {
        switch state {
        case .loading:
            VStack(spacing: 12) {
                ProgressView()
                Text("Loading").dbCaption()
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
            .accessibilityIdentifier("state_loading")
        case .empty:
            EmptyStateView(spec: empty)
        case .error(let message):
            VStack(spacing: 12) {
                Image(systemName: DBIcon.error)
                    .font(.system(size: 36))
                    .foregroundColor(DB.error)
                Text("Something went wrong").dbTitle()
                Text(message).dbCaption().multilineTextAlignment(.center)
                if let onRetry = onRetry {
                    Button("Try again", action: onRetry)
                        .buttonStyle(.dbTonal)
                        .frame(maxWidth: 220)
                        .accessibilityIdentifier("state_retry")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
            .padding(.horizontal, 24)
            .accessibilityIdentifier("state_error")
        case .content(let value):
            content(value)
        }
    }
}

struct EmptyStateView: View {
    let spec: EmptySpec

    var body: some View {
        VStack(spacing: 10) {
            IconBubble(systemName: spec.icon, tone: .neutral, size: 56)
            Text(spec.title).dbTitle().multilineTextAlignment(.center)
            if let text = spec.text {
                Text(text).dbCaption().multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("state_empty")
    }
}

// MARK: - Small pieces

struct IconBubble: View {
    let systemName: String
    var tone: Tone = .primary
    var size: CGFloat = DB.iconBubble

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundColor(tone.foreground)
            .frame(width: size, height: size)
            .background(tone.background)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

struct Pill: View {
    let text: String
    var tone: Tone = .neutral

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .lineLimit(1)
            .foregroundColor(tone.foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(tone.background)
            .clipShape(Capsule())
    }
}

struct SectionHeader: View {
    let title: String
    var action: String?
    var actionId: String?
    var onAction: (() -> Void)?

    var body: some View {
        HStack {
            Text(title).dbTitle().accessibilityAddTraits(.isHeader)
            Spacer()
            if let action = action, let onAction = onAction {
                Button(action, action: onAction)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(DB.primary)
                    .accessibilityIdentifier(actionId ?? "section_action")
            }
        }
        .padding(.top, DB.spaceXL)
        .padding(.bottom, DB.spaceS)
    }
}

/// List row: icon bubble, title, subtitle, trailing amount (USD API value, shown in the display currency).
struct ListRow: View {
    @ObservedObject private var money = MoneyFormat.shared

    let title: String?
    var subtitle: String?
    var icon: String = DBIcon.receipt
    var tone: Tone = .neutral
    var amountUsd: Decimal?
    var signed: Bool = true
    var meta: String?
    var trailingPill: String?
    var trailingPillTone: Tone = .neutral
    var showChevron: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            IconBubble(systemName: icon, tone: tone)
            VStack(alignment: .leading, spacing: 2) {
                Text(title ?? "").dbBody().fontWeight(.semibold).lineLimit(2)
                if let subtitle = subtitle, !subtitle.isEmpty {
                    Text(subtitle).dbCaption().lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                if let amount = amountUsd {
                    Text(signed ? money.formatSigned(amount) : money.format(amount))
                        .dbAmount()
                        .foregroundColor(amount > 0 && signed ? DB.amountPositive : DB.onSurface)
                }
                if let meta = meta, !meta.isEmpty {
                    Text(meta).dbCaption().lineLimit(1)
                }
                if let pill = trailingPill, !pill.isEmpty {
                    Pill(text: pill, tone: trailingPillTone)
                }
            }
            if showChevron {
                Image(systemName: DBIcon.chevron).font(.system(size: 13, weight: .semibold)).foregroundColor(DB.onSurfaceVariant)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

/// Divider-separated card of rows.
struct RowsCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.vertical, 4)
            .dbCard()
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle().fill(DB.outline).frame(height: 1).padding(.leading, 66)
    }
}

struct StatTile: View {
    let label: String
    let value: String
    var icon: String = DBIcon.chart
    var tone: Tone = .primary
    var sub: String?
    var id: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                IconBubble(systemName: icon, tone: tone, size: 28)
                Text(label).dbCaption().lineLimit(1)
            }
            Text(value).font(.system(size: 20, weight: .bold)).monospacedDigit().foregroundColor(DB.onSurface)
                .lineLimit(1).minimumScaleFactor(0.7)
            if let sub = sub, !sub.isEmpty {
                Text(sub).dbCaption().lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dbCard(padding: 12)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id ?? "stat_tile")
    }
}

/// Large tappable tile of the Pay / Plan hubs.
struct HubTile: View {
    let title: String
    let subtitle: String
    let icon: String
    var tone: Tone = .primary
    var id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                IconBubble(systemName: icon, tone: tone, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).dbTitle()
                    Text(subtitle).dbCaption().multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: DBIcon.chevron).font(.system(size: 13, weight: .semibold)).foregroundColor(DB.onSurfaceVariant)
            }
            .padding(14)
            .dbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

struct AccountCard: View {
    @ObservedObject private var money = MoneyFormat.shared
    let account: Account
    var action: (() -> Void)?

    var body: some View {
        let tone = TransactionVisuals.accountTone(account.category)
        Button(action: { action?() }) {
            HStack(spacing: 12) {
                IconBubble(systemName: TransactionVisuals.accountIcon(account.category), tone: tone, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(account.name ?? "").dbBody().fontWeight(.semibold).lineLimit(1)
                    Text(TransactionVisuals.maskAccountNumber(account.accountNumber)).dbCaption()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(money.format(account.balance)).dbAmount().foregroundColor(DB.onSurface)
                    if let type = account.type ?? account.category, !type.isEmpty {
                        Pill(text: type, tone: tone)
                    }
                }
            }
            .padding(14)
            .dbCard()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(account.name ?? ""), balance \(money.format(account.balance))")
        .accessibilityIdentifier("account_card")
    }
}

struct ProgressBarView: View {
    let value: Double   // 0...1
    var tone: Tone = .primary
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(DB.surfaceVariant)
                Capsule().fill(tone.foreground)
                    .frame(width: max(0, min(1, value)) * proxy.size.width)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Form controls

struct DBTextField: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var prefix: String?
    var error: String?
    var helper: String?
    var keyboard: UIKeyboardType = .default
    var secure: Bool = false
    var capitalization: TextInputAutocapitalization = .sentences
    var autocorrect: Bool = true
    var id: String = ""
    var multiline: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
            HStack(spacing: 6) {
                if let prefix = prefix {
                    Text(prefix).foregroundColor(DB.onSurfaceVariant)
                }
                if secure {
                    SecureField(placeholder, text: $text)
                        .textContentType(.password)
                        .accessibilityIdentifier(id)
                } else if multiline {
                    TextField(placeholder, text: $text, axis: .vertical)
                        .lineLimit(3...6)
                        .keyboardType(keyboard)
                        .accessibilityIdentifier(id)
                } else {
                    TextField(placeholder, text: $text)
                        .keyboardType(keyboard)
                        .textInputAutocapitalization(capitalization)
                        .autocorrectionDisabled(keyboard != .default || !autocorrect)
                        .accessibilityIdentifier(id)
                }
            }
            .font(.system(size: 16))
            .foregroundColor(DB.onSurface)
            .padding(.horizontal, 14)
            .frame(minHeight: 52, alignment: .center)
            .background(DB.surface)
            .clipShape(RoundedRectangle(cornerRadius: DB.radiusInput, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DB.radiusInput, style: .continuous)
                .stroke(error == nil ? DB.outlineStrong : DB.error, lineWidth: error == nil ? 1 : 1.5).allowsHitTesting(false))
            if let error = error {
                Text(error).font(.system(size: 12)).foregroundColor(DB.error)
                    .accessibilityIdentifier(id.isEmpty ? "field_error" : id + "_error")
            } else if let helper = helper {
                Text(helper).dbCaption()
            }
        }
    }
}

struct PickerOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var id: Value { value }
}

/// Outlined dropdown (Android exposed dropdown menu).
struct DBPicker<Value: Hashable>: View {
    let label: String
    let options: [PickerOption<Value>]
    @Binding var selection: Value?
    var placeholder: String = "Select"
    var error: String?
    var id: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 13, weight: .bold)).foregroundColor(DB.onSurfaceVariant)
            Menu {
                ForEach(options) { option in
                    Button(option.title) { selection = option.value }
                }
            } label: {
                HStack {
                    Text(options.first(where: { $0.value == selection })?.title ?? placeholder)
                        .font(.system(size: 16))
                        .foregroundColor(selection == nil ? DB.onSurfaceVariant : DB.onSurface)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundColor(DB.onSurfaceVariant)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(DB.surface)
                .clipShape(RoundedRectangle(cornerRadius: DB.radiusInput, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: DB.radiusInput, style: .continuous)
                    .stroke(error == nil ? DB.outlineStrong : DB.error, lineWidth: error == nil ? 1 : 1.5).allowsHitTesting(false))
            }
            .accessibilityIdentifier(id)
            if let error = error {
                Text(error).font(.system(size: 12)).foregroundColor(DB.error)
            }
        }
    }
}

/// Segmented tabs used inside screens (Send / History, Pay a bill / Scheduled / ...).
struct DBSegmented<Value: Hashable>: View {
    let options: [PickerOption<Value>]
    @Binding var selection: Value
    var idPrefix: String = "tab"

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .foregroundColor(selection == option.value ? DB.onPrimaryContainer : DB.onSurfaceVariant)
                        .background(selection == option.value ? DB.primaryContainer : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("\(idPrefix)_\(option.title.lowercased().replacingOccurrences(of: " ", with: "_"))")
                .accessibilityAddTraits(selection == option.value ? .isSelected : [])
            }
        }
        .padding(4)
        .background(DB.surfaceVariant)
        .clipShape(RoundedRectangle(cornerRadius: DB.radiusButton, style: .continuous))
    }
}

struct DBToggleRow: View {
    let title: String
    @Binding var isOn: Bool
    var id: String = ""
    var disabled: Bool = false

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title).dbBody()
        }
        .tint(DB.primary)
        .disabled(disabled)
        .accessibilityIdentifier(id)
    }
}

// MARK: - Layout helpers

/// Standard scrolling screen: page background, 16pt padding, pull-to-refresh.
struct ScreenScroll<Content: View>: View {
    var refresh: (() async -> Void)?
    @ViewBuilder var content: () -> Content

    var body: some View {
        let scroll = ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(.horizontal, DB.screenPadding)
            .padding(.bottom, DB.spaceXL)
            .padding(.top, DB.spaceS)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(DB.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)

        if let refresh = refresh {
            scroll.refreshable { await refresh() }
        } else {
            scroll
        }
    }
}

extension View {
    func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// MARK: - Account / transaction visuals

enum TransactionVisuals {
    static func accountIcon(_ category: String?) -> String {
        switch category?.uppercased() {
        case "SAV": return DBIcon.savings
        case "LON": return DBIcon.bank
        default: return DBIcon.accounts
        }
    }

    static func accountTone(_ category: String?) -> Tone {
        switch category?.uppercased() {
        case "SAV": return .success
        case "LON": return .warning
        default: return .primary
        }
    }

    static func transactionIcon(amount: Decimal?, typeCode: String? = nil) -> String {
        if typeCode?.uppercased() == "XFR" { return DBIcon.swap }
        if let amount = amount, amount > 0 { return DBIcon.down }
        return DBIcon.up
    }

    static func transactionTone(_ amount: Decimal?) -> Tone {
        if let amount = amount, amount > 0 { return .success }
        return .neutral
    }

    /// "•••• 1234" from an account number.
    static func maskAccountNumber(_ number: String?) -> String {
        let digits = (number ?? "").filter { $0.isLetter || $0.isNumber }
        return digits.count <= 4 ? digits : "•••• " + digits.suffix(4)
    }

    /// "…0004" for an account number.
    static func shortMask(_ number: String?) -> String {
        let digits = (number ?? "").trimmingCharacters(in: .whitespaces)
        return digits.count <= 4 ? digits : "…" + digits.suffix(4)
    }
}

/// Footer shown on Registration, Home and About.
struct DemoDisclaimer: View {
    var body: some View {
        Text("Demo application \u{2014} not a real financial institution.")
            .font(.system(size: 12))
            .foregroundColor(DB.onSurfaceVariant)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .accessibilityIdentifier("demo_disclaimer")
    }
}
