//
//  Theme.swift
//  Digital Bank
//
//  Design tokens of the refreshed look (same palette, radii and spacing as the Android app), light + dark.
//

import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(UIColor(hex: hex))
    }

    /// Colour that switches with the system appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

enum DB {

    // Brand tokens
    static let navy = Color(hex: 0x0B1F3A)
    static let navy2 = Color(hex: 0x132B4F)
    static let teal = Color(hex: 0x12B5A6)
    static let heroText = Color.white
    static let heroTextMuted = Color(hex: 0xB8C4D9)

    // Theme-dependent
    static let background = Color(light: 0xF4F6FB, dark: 0x07111F)
    static let surface = Color(light: 0xFFFFFF, dark: 0x0E1C31)
    static let surfaceVariant = Color(light: 0xEEF2F9, dark: 0x16263F)
    static let onSurface = Color(light: 0x0F172A, dark: 0xE7ECF5)
    static let onSurfaceVariant = Color(light: 0x64748B, dark: 0x94A3B8)
    static let outline = Color(light: 0xE5E9F2, dark: 0x22344F)
    static let outlineStrong = Color(light: 0xCBD3E1, dark: 0x33496A)
    static let primary = Color(light: 0x1463FF, dark: 0x6A9BFF)
    static let onPrimary = Color(light: 0xFFFFFF, dark: 0x001A4D)
    static let primaryContainer = Color(light: 0xE3ECFF, dark: 0x123A8C)
    static let onPrimaryContainer = Color(light: 0x0A3A99, dark: 0xDCE6FF)
    static let secondary = Color(light: 0x12B5A6, dark: 0x3FD2C3)
    static let error = Color(light: 0xDC2626, dark: 0xF87171)
    static let onError = Color(light: 0xFFFFFF, dark: 0x450A0A)
    static let errorContainer = Color(light: 0xFDE2E2, dark: 0x5C1515)
    static let unreadHighlight = Color(light: 0xEEF4FF, dark: 0x132B4F)
    static let amountPositive = Color(light: 0x16A34A, dark: 0x4ADE80)

    // Radii / spacing
    static let radiusCard: CGFloat = 14
    static let radiusButton: CGFloat = 12
    static let radiusInput: CGFloat = 10
    static let spaceXS: CGFloat = 4
    static let spaceS: CGFloat = 8
    static let spaceM: CGFloat = 12
    static let spaceL: CGFloat = 16
    static let spaceXL: CGFloat = 24
    static let screenPadding: CGFloat = 16
    static let iconBubble: CGFloat = 40
    static let buttonHeight: CGFloat = 52
}

// MARK: - Tone (pills, icon bubbles, notification rows)

enum Tone {
    case primary, success, warning, danger, info, neutral

    var background: Color {
        switch self {
        case .primary: return Color(light: 0xE3ECFF, dark: 0x13306B)
        case .success: return Color(light: 0xDCFCE7, dark: 0x0F3A24)
        case .warning: return Color(light: 0xFEF3C7, dark: 0x3D2A07)
        case .danger: return Color(light: 0xFEE2E2, dark: 0x45141A)
        case .info: return Color(light: 0xD9F5F2, dark: 0x0B3A36)
        case .neutral: return Color(light: 0xEEF2F9, dark: 0x1C2B44)
        }
    }

    var foreground: Color {
        switch self {
        case .primary: return Color(light: 0x1463FF, dark: 0x93B4FF)
        case .success: return Color(light: 0x15803D, dark: 0x4ADE80)
        case .warning: return Color(light: 0xB45309, dark: 0xFBBF24)
        case .danger: return Color(light: 0xB91C1C, dark: 0xF87171)
        case .info: return Color(light: 0x0F766E, dark: 0x5EEAD4)
        case .neutral: return Color(light: 0x475569, dark: 0xCBD5E1)
        }
    }

    /// Backend tone ("primary"/"success"/...) or status (ACTIVE, COMPLETED, PAID, FUNDED, OK, WARNING, FAILED, ...).
    static func of(_ value: String?) -> Tone {
        switch value?.trimmingCharacters(in: .whitespaces).uppercased() {
        case "PRIMARY": return .primary
        case "SUCCESS", "OK", "ACTIVE", "COMPLETED", "PAID", "FUNDED", "REFUNDED", "RECEIVED": return .success
        case "WARNING", "PENDING", "PENDING_REVIEW", "SUBMITTED", "DUE": return .warning
        case "DANGER", "ERROR", "FAILED", "OVER", "DECLINED", "REJECTED", "OVERDUE": return .danger
        case "INFO", "SENT", "SCHEDULED", "FROZEN": return .info
        default: return .neutral
        }
    }
}

// MARK: - Icons (SF Symbols equivalent of the Android drawables)

enum DBIcon {
    static let home = "house"
    static let accounts = "wallet.pass"
    static let send = "paperplane"
    static let plan = "chart.pie"
    static let atm = "banknote"
    static let receipt = "doc.text"
    static let swap = "arrow.left.arrow.right"
    static let flag = "flag"
    static let repeatArrows = "arrow.triangle.2.circlepath"
    static let statement = "doc.plaintext"
    static let warning = "exclamationmark.triangle"
    static let bank = "building.columns"
    static let bell = "bell"
    static let person = "person.circle"
    static let check = "checkmark"
    static let delete = "trash"
    static let chevron = "chevron.right"
    static let down = "arrow.down"
    static let up = "arrow.up"
    static let card = "creditcard"
    static let lock = "lock"
    static let lockOpen = "lock.open"
    static let savings = "banknote"
    static let chart = "chart.bar"
    static let info = "info.circle"
    static let server = "server.rack"
    static let addCircle = "plus.circle"
    static let inbox = "tray"
    static let error = "exclamationmark.circle"
}

// MARK: - Card, buttons

struct DBCardModifier: ViewModifier {
    var padding: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(DB.surface)
            .clipShape(RoundedRectangle(cornerRadius: DB.radiusCard, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DB.radiusCard, style: .continuous).stroke(DB.outline, lineWidth: 1).allowsHitTesting(false))
    }
}

extension View {
    /// Flat card: 1pt border, 14pt corners.
    func dbCard(padding: CGFloat = 0) -> some View {
        modifier(DBCardModifier(padding: padding))
    }
}

struct DBButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, tonal, danger, text, dangerText }

    var kind: Kind = .primary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: DB.radiusButton, style: .continuous)
        return configuration.label
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(foreground)
            .frame(maxWidth: (kind == .text || kind == .dangerText) ? nil : .infinity)
            .frame(minHeight: (kind == .text || kind == .dangerText) ? 36 : DB.buttonHeight)
            .padding(.horizontal, (kind == .text || kind == .dangerText) ? 8 : 16)
            .background(background.clipShape(shape))
            .overlay(shape.stroke(kind == .secondary ? DB.outlineStrong : Color.clear, lineWidth: 1))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .contentShape(shape)
    }

    private var foreground: Color {
        switch kind {
        case .primary: return DB.onPrimary
        case .secondary: return DB.primary
        case .tonal: return DB.onPrimaryContainer
        case .danger: return DB.onError
        case .text: return DB.primary
        case .dangerText: return DB.error
        }
    }

    private var background: Color {
        switch kind {
        case .primary: return DB.primary
        case .secondary, .text, .dangerText: return Color.clear
        case .tonal: return DB.primaryContainer
        case .danger: return DB.error
        }
    }
}

extension ButtonStyle where Self == DBButtonStyle {
    static var dbPrimary: DBButtonStyle { DBButtonStyle(kind: .primary) }
    static var dbSecondary: DBButtonStyle { DBButtonStyle(kind: .secondary) }
    static var dbTonal: DBButtonStyle { DBButtonStyle(kind: .tonal) }
    static var dbDanger: DBButtonStyle { DBButtonStyle(kind: .danger) }
    static var dbText: DBButtonStyle { DBButtonStyle(kind: .text) }
    static var dbDangerText: DBButtonStyle { DBButtonStyle(kind: .dangerText) }
}

// MARK: - Text styles

extension View {
    func dbTitle() -> some View {
        font(.system(size: 16, weight: .bold)).foregroundColor(DB.onSurface)
    }

    func dbBody() -> some View {
        font(.system(size: 14)).foregroundColor(DB.onSurface)
    }

    func dbCaption() -> some View {
        font(.system(size: 12)).foregroundColor(DB.onSurfaceVariant)
    }

    func dbAmount() -> some View {
        font(.system(size: 16, weight: .bold)).monospacedDigit()
    }
}
