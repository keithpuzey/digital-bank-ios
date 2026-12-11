//
//  CardsView.swift
//  Digital Bank
//
//  Debit cards: freeze, usage controls, daily limits, report lost or stolen.
//

import SwiftUI

struct CardsView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    @State private var cards: LoadState<[Card]> = .loading
    @State private var replaceTarget: Card?
    @State private var replacedMessage: String?

    var body: some View {
        ScreenScroll(refresh: { await load() }) {
            Text("Freeze a card instantly, choose where it works and set daily limits.")
                .dbCaption().padding(.bottom, 12)
            StateView(state: cards,
                      empty: EmptySpec(title: "No cards yet",
                                       text: "Debit cards are issued automatically for checking accounts. Open a checking account to get a card.",
                                       icon: DBIcon.card),
                      onRetry: { Task { await load() } }) { list in
                VStack(spacing: 16) {
                    ForEach(list) { card in
                        CardPanel(card: card, onChanged: { updated in replace(updated) },
                                  onReport: { replaceTarget = card },
                                  onRefresh: { Task { await load() } })
                    }
                }
            }
        }
        .shellBar("Cards")
        .task { await load() }
        .alert("Report card lost or stolen?", isPresented: Binding(get: { replaceTarget != nil }, set: { if !$0 { replaceTarget = nil } })) {
            Button("Cancel and replace", role: .destructive) { if let c = replaceTarget { replaceCard(c) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your card ending in \(replaceTarget?.lastFour ?? "") will be cancelled immediately and can't be used again. We'll issue a replacement card with a new number for the same account.")
        }
        .alert("Replacement card issued", isPresented: Binding(get: { replacedMessage != nil }, set: { if !$0 { replacedMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(replacedMessage ?? "")
        }
    }

    private func replace(_ updated: Card) {
        guard case .content(var list) = cards, let index = list.firstIndex(where: { $0.id == updated.id }) else { return }
        list[index] = updated
        cards = .content(list)
    }

    private func replaceCard(_ card: Card) {
        guard let id = card.id else { return }
        Task {
            switch await Bank.replaceCard(id: id) {
            case .success(let newCard):
                replacedMessage = "Your old card was cancelled. Your new card ends in \(newCard.lastFour ?? "")."
                await load()
            case .failure(let error):
                app.report(error)
                await load()
            }
        }
    }

    private func load() async {
        await money.refresh()
        switch await Bank.cards() {
        case .success(let list): cards = list.isEmpty ? .empty : .content(list)
        case .failure(let error):
            if cards.content == nil && !error.isSessionExpired { cards = .error(error.message) } else { app.report(error) }
        }
    }
}

struct CardPanel: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    let card: Card
    let onChanged: (Card) -> Void
    let onReport: () -> Void
    let onRefresh: () -> Void

    @State private var spendText = ""
    @State private var atmText = ""
    @State private var limitErrors: (spend: String?, atm: String?) = (nil, nil)
    @State private var busy = false

    private var status: String { (card.status ?? "").uppercased() }
    private var isActive: Bool { status == "ACTIVE" }
    private var isFrozen: Bool { status == "FROZEN" }
    private var usable: Bool { isActive || isFrozen }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            visual
            if isFrozen {
                Text("This card is frozen. New purchases and withdrawals are declined until you unfreeze it.")
                    .dbCaption().accessibilityIdentifier("card_frozen_hint")
            } else if status == "REPLACED" {
                Text("This card was replaced and can no longer be used.").dbCaption()
            } else if status == "CANCELLED" {
                Text("This card was cancelled and can no longer be used.").dbCaption()
            }
            if usable {
                Button(isFrozen ? "Unfreeze card" : "Freeze card") { toggleFreeze() }
                    .buttonStyle(DBButtonStyle(kind: isFrozen ? .primary : .tonal))
                    .disabled(busy)
                    .accessibilityIdentifier("card_freeze_\(card.id ?? 0)")

                VStack(alignment: .leading, spacing: 8) {
                    Text("Where this card works").dbTitle()
                    control("Online purchases", card.onlineEnabled ?? true, "online") { CardControlsRequest(online: $0) }
                    control("International use", card.internationalEnabled ?? false, "international") { CardControlsRequest(international: $0) }
                    control("ATM withdrawals", card.atmEnabled ?? true, "atm") { CardControlsRequest(atm: $0) }
                    control("Contactless payments", card.contactlessEnabled ?? true, "contactless") { CardControlsRequest(contactless: $0) }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Daily limits").dbTitle()
                    DBTextField(label: "Daily spend limit", text: $spendText, placeholder: "0.00", prefix: money.current.symbol,
                                error: limitErrors.spend, keyboard: .decimalPad, id: "card_spend_limit_\(card.id ?? 0)")
                    DBTextField(label: "Daily ATM limit", text: $atmText, placeholder: "0.00", prefix: money.current.symbol,
                                error: limitErrors.atm, keyboard: .decimalPad, id: "card_atm_limit_\(card.id ?? 0)")
                    Button("Save limits") { saveLimits() }
                        .buttonStyle(.dbSecondary).disabled(busy)
                        .accessibilityIdentifier("card_save_limits_\(card.id ?? 0)")
                }

                Button("Report lost or stolen") { onReport() }
                    .buttonStyle(.dbDangerText)
                    .accessibilityIdentifier("card_report_\(card.id ?? 0)")
            }
        }
        .padding(16)
        .dbCard()
        .onAppear { syncLimits() }
        .onChange(of: card) { _ in syncLimits() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card_panel_\(card.id ?? 0)")
    }

    private var visual: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(card.network ?? "").font(.system(size: 14, weight: .bold)).foregroundColor(.white.opacity(0.85))
                Spacer()
                Pill(text: statusText, tone: Tone.of(status))
            }
            Text(card.maskedNumber ?? "•••• •••• •••• \(card.lastFour ?? "")")
                .font(.system(size: 20, weight: .semibold, design: .monospaced))
                .foregroundColor(.white)
                .lineLimit(1).minimumScaleFactor(0.7)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cardholder").font(.system(size: 10)).foregroundColor(DB.heroTextMuted)
                    Text(card.cardholderName ?? "").font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Expires").font(.system(size: 10)).foregroundColor(DB.heroTextMuted)
                    Text(card.expiry ?? "").font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                }
            }
            if let account = card.accountName {
                Text(account).font(.system(size: 12)).foregroundColor(DB.heroTextMuted)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: usable ? [DB.navy, DB.primary] : [Color.gray, Color.gray.opacity(0.6)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .opacity(isFrozen ? 0.75 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(card.network ?? "") card ending in \(card.lastFour ?? ""), \(statusText)")
    }

    private var statusText: String {
        switch status {
        case "ACTIVE": return "Active"
        case "FROZEN": return "Frozen"
        case "REPLACED": return "Replaced"
        case "CANCELLED": return "Cancelled"
        default: return card.status ?? ""
        }
    }

    private func control(_ title: String, _ value: Bool, _ key: String, _ request: @escaping (Bool) -> CardControlsRequest) -> some View {
        DBToggleRow(title: title,
                    isOn: Binding(get: { value }, set: { newValue in setControl(title, newValue, request(newValue)) }),
                    id: "card_switch_\(key)_\(card.id ?? 0)", disabled: !isActive || busy)
    }

    private func syncLimits() {
        if let spend = card.dailySpendLimit { spendText = money.toInputText(spend) }
        if let atm = card.dailyAtmLimit { atmText = money.toInputText(atm) }
    }

    private func toggleFreeze() {
        guard let id = card.id else { return }
        busy = true
        Task {
            defer { busy = false }
            let result = isFrozen ? await Bank.unfreezeCard(id: id) : await Bank.freezeCard(id: id)
            switch result {
            case .success(let updated):
                onChanged(updated)
                app.showToast("Card ending in \(card.lastFour ?? "") \(isFrozen ? "unfrozen" : "frozen")")
            case .failure(let error):
                app.report(error)
                onRefresh()
            }
        }
    }

    private func setControl(_ title: String, _ value: Bool, _ request: CardControlsRequest) {
        guard let id = card.id else { return }
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.setCardControls(id: id, request) {
            case .success(let updated):
                onChanged(updated)
                app.showToast("\(title) turned \(value ? "on" : "off")")
            case .failure(let error):
                app.report(error)
                onRefresh()
            }
        }
    }

    private func saveLimits() {
        guard let id = card.id else { return }
        let spendError = spendText.trimmingCharacters(in: .whitespaces).isEmpty ? "Enter a limit" : money.validateInput(spendText)
        let atmError = atmText.trimmingCharacters(in: .whitespaces).isEmpty ? "Enter a limit" : money.validateInput(atmText)
        limitErrors = (spendError, atmError)
        guard spendError == nil, atmError == nil, let spend = money.parseInput(spendText), let atm = money.parseInput(atmText) else { return }
        hideKeyboard()
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.setCardLimits(id: id, CardLimitsRequest(dailySpendLimit: spend, dailyAtmLimit: atm)) {
            case .success(let updated):
                onChanged(updated)
                app.showToast("Daily limits saved")
            case .failure(let error):
                app.report(error)
            }
        }
    }
}
