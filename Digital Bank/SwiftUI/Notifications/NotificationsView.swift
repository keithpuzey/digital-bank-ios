//
//  NotificationsView.swift
//  Digital Bank
//
//  Notification list with mark read / unread, delete, mark all read, and deep links.
//

import SwiftUI

struct NotificationsView: View {
    @EnvironmentObject private var app: AppState

    @State private var state: LoadState<[AppNotification]> = .loading

    var body: some View {
        ScreenScroll(refresh: { await load() }) {
            StateView(state: state,
                      empty: EmptySpec(title: "No notifications", text: "Payments, alerts and updates will show up here.", icon: DBIcon.bell),
                      onRetry: { Task { await load() } }) { list in
                let unread = list.filter { $0.read != true }.count
                HStack {
                    Text(unread == 0 ? "You're all caught up" : "\(unread) unread").dbCaption()
                        .accessibilityIdentifier("notifications_unread_count")
                    Spacer()
                    if unread > 0 {
                        Button("Mark all read") { markAll() }
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(DB.primary)
                            .accessibilityIdentifier("notifications_mark_all")
                    }
                }
                .padding(.bottom, 8)
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.offset) { index, item in
                        if index > 0 { RowDivider() }
                        row(item)
                    }
                }
                .padding(.vertical, 4)
                .dbCard()
            }
        }
        .shellBar("Notifications")
        .task { await load() }
    }

    private func row(_ item: AppNotification) -> some View {
        let unread = item.read != true
        return HStack(alignment: .top, spacing: 12) {
            IconBubble(systemName: icon(item), tone: Tone.of(item.tone))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.content ?? "").dbBody().fontWeight(unread ? .semibold : .regular).multilineTextAlignment(.leading)
                Text([item.typeLabel, Dates.relative(item.timestamp)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).dbCaption()
            }
            Spacer(minLength: 4)
            if unread { Circle().fill(DB.primary).frame(width: 8, height: 8).padding(.top, 6) }
            Menu {
                Button(unread ? "Mark as read" : "Mark as unread") { mark(item, read: unread) }
                Button("Delete", role: .destructive) { delete(item) }
            } label: {
                Image(systemName: "ellipsis").foregroundColor(DB.onSurfaceVariant).frame(width: 32, height: 32)
            }
            .accessibilityLabel("More options")
            .accessibilityIdentifier("notification_menu_\(item.id ?? 0)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(unread ? DB.unreadHighlight : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { open(item) }
        .accessibilityIdentifier("notification_\(item.id ?? 0)")
    }

    private func icon(_ item: AppNotification) -> String {
        switch (item.type ?? "").uppercased() {
        case "PAYMENT", "P2P", "BILLPAY", "BILL_PAY": return DBIcon.send
        case "GOAL", "GOALS": return DBIcon.flag
        case "BUDGET", "BUDGETS": return DBIcon.plan
        case "CARD", "CARDS": return DBIcon.card
        case "LOAN", "LOANS": return DBIcon.bank
        case "DISPUTE", "DISPUTES", "ALERT", "SECURITY": return DBIcon.warning
        default: return DBIcon.bell
        }
    }

    private func open(_ item: AppNotification) {
        if item.read != true { mark(item, read: true, quiet: true) }
        if !app.openLink(item.link) { /* no in-app equivalent: stay here */ }
    }

    private func replace(_ item: AppNotification, read: Bool) {
        guard case .content(var list) = state, let index = list.firstIndex(where: { $0.id == item.id }) else { return }
        list[index].read = read
        state = .content(list)
    }

    private func mark(_ item: AppNotification, read: Bool, quiet: Bool = false) {
        guard let id = item.id else { return }
        replace(item, read: read)
        Task {
            switch await Bank.markNotification(id: id, read: read) {
            case .success: await app.refreshBadge()
            case .failure(let error):
                replace(item, read: !read)
                if !quiet { app.report(error) }
            }
        }
    }

    private func markAll() {
        Task {
            switch await Bank.markAllNotificationsRead() {
            case .success:
                await load()
                await app.refreshBadge()
            case .failure(let error): app.report(error)
            }
        }
    }

    private func delete(_ item: AppNotification) {
        guard let id = item.id else { return }
        Task {
            switch await Bank.deleteNotification(id: id) {
            case .success:
                app.showToast("Notification deleted")
                await load()
                await app.refreshBadge()
            case .failure(let error): app.report(error)
            }
        }
    }

    private func load() async {
        switch await Bank.notifications() {
        case .success(let list): state = list.isEmpty ? .empty : .content(list)
        case .failure(let error):
            if state.content == nil && !error.isSessionExpired { state = .error(error.message) } else { app.report(error) }
        }
    }
}
