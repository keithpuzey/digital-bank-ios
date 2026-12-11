//
//  PayHubView.swift
//  Digital Bank
//
//  Pay tab hub + shared helpers for the Pay screens.
//

import SwiftUI

struct PayHubView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ScreenScroll {
            Text("Move money between your accounts or pay people and bills.")
                .dbCaption()
                .padding(.bottom, 12)
                .accessibilityIdentifier("pay_intro")
            VStack(spacing: 10) {
                HubTile(title: "Send Money", subtitle: "Pay another Digital Bank customer by email",
                        icon: DBIcon.send, tone: .primary, id: "pay_tile_send") { app.open(.sendMoney) }
                HubTile(title: "Bill Pay", subtitle: "Pay or schedule bills to your payees",
                        icon: DBIcon.receipt, tone: .info, id: "pay_tile_bill") { app.open(.billPay) }
                HubTile(title: "Transfer", subtitle: "Move money between your accounts",
                        icon: DBIcon.swap, tone: .success, id: "pay_tile_transfer") { app.open(.transfer) }
                HubTile(title: "Deposit / Withdraw", subtitle: "Add or take money from an account",
                        icon: DBIcon.down, tone: .warning, id: "pay_tile_deposit") { app.open(.depositWithdraw) }
            }
        }
        .shellBar("Pay")
    }
}

/// One Idempotency-Key per user action: the same key is returned while the request is unchanged (retries).
final class IdempotencyKeys {
    private var fingerprint: String?
    private var key: String?

    func key(for fingerprint: String) -> String {
        if self.fingerprint == fingerprint, let key = key { return key }
        let fresh = APIClient.newIdempotencyKey()
        self.fingerprint = fingerprint
        self.key = fresh
        return fresh
    }

    func reset() {
        fingerprint = nil
        key = nil
    }
}

enum PayValidation {
    static let memoMax = 140
    static let isEmail: (String) -> Bool = {
        $0.range(of: "^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", options: .regularExpression) != nil
    }
    static let isReference: (String) -> Bool = {
        $0.range(of: "^[A-Za-z0-9-]{4,30}$", options: .regularExpression) != nil
    }
    static func memoError(_ text: String) -> String? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).count > memoMax ? "Memo can be at most \(memoMax) characters" : nil
    }
    static func memoOrNil(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

/// Success card used at the end of the Pay flows.
struct SuccessCard: View {
    let title: String
    var detail: String?
    var icon: String = DBIcon.check
    var tone: Tone = .success

    var body: some View {
        VStack(spacing: 10) {
            IconBubble(systemName: icon, tone: tone, size: 64)
            Text(title).font(.system(size: 20, weight: .bold)).foregroundColor(DB.onSurface).multilineTextAlignment(.center)
            if let detail = detail {
                Text(detail).dbCaption().multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .dbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("success_card")
    }
}
