//
//  MainShell.swift
//  Digital Bank
//
//  Signed-in chrome: top bar (title, notification bell + badge, profile menu), bottom tab bar (5 tabs),
//  one NavigationStack per tab (Android AppShell).
//

import SwiftUI

struct MainShell: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        TabView(selection: tabSelection) {
            ForEach(Tab.allCases) { tab in
                NavigationStack(path: app.binding(for: tab)) {
                    root(for: tab)
                        .navigationDestination(for: Route.self) { route in
                            RouteView(route: route)
                        }
                }
                .tabItem {
                    Label(tab.title, systemImage: tab.icon)
                        .accessibilityIdentifier(tab.accessibilityId)
                }
                .tag(tab)
            }
        }
        .tint(DB.primary)
        .sheet(isPresented: $app.showProfileMenu) {
            ProfileMenuSheet()
                .environmentObject(app)
        }
        .task { await app.refreshBadge() }
    }

    /// Re-selecting the current tab returns to its root screen.
    private var tabSelection: Binding<Tab> {
        Binding(
            get: { app.tab },
            set: { newValue in
                if newValue == app.tab {
                    app.paths[newValue] = []
                } else {
                    app.tab = newValue
                }
            }
        )
    }

    @ViewBuilder
    private func root(for tab: Tab) -> some View {
        switch tab {
        case .home: HomeView()
        case .accounts: AccountsView()
        case .pay: PayHubView()
        case .plan: PlanHubView()
        case .atms: AtmView()
        }
    }
}

// MARK: - Top bar

/// Title + notification bell (with unread badge) + profile menu, shown on every signed-in screen.
struct ShellBar: ViewModifier {
    @EnvironmentObject private var app: AppState
    let title: String

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(DB.surface, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        app.go(.notifications)
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: DBIcon.bell)
                                .font(.system(size: 18))
                                .frame(width: 32, height: 32)
                            if app.unreadCount > 0 {
                                Text(app.unreadCount > 99 ? "99+" : "\(app.unreadCount)")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 4)
                                    .frame(minWidth: 16, minHeight: 16)
                                    .background(DB.error)
                                    .clipShape(Capsule())
                                    .offset(x: 6, y: -4)
                                    .accessibilityIdentifier("toolbar_notifications_badge")
                            }
                        }
                    }
                    .accessibilityLabel(app.unreadCount > 0 ? "Notifications, \(app.unreadCount) unread" : "Notifications")
                    .accessibilityIdentifier("toolbar_notifications")

                    Button {
                        app.showProfileMenu = true
                    } label: {
                        Image(systemName: DBIcon.person)
                            .font(.system(size: 20))
                            .frame(width: 32, height: 32)
                    }
                    .accessibilityLabel("Profile menu")
                    .accessibilityIdentifier("toolbar_profile_menu")
                }
            }
    }
}

extension View {
    func shellBar(_ title: String) -> some View {
        modifier(ShellBar(title: title))
    }
}

// MARK: - Profile menu

struct ProfileMenuSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconBubble(systemName: DBIcon.person, tone: .primary, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("My profile").dbTitle()
                    Text(SessionStore.shared.username ?? "").dbCaption()
                        .accessibilityIdentifier("profile_menu_username")
                }
                Spacer()
            }
            .padding(.bottom, 12)

            VStack(spacing: 0) {
                row("Cards", DBIcon.card, "profile_menu_cards", .cards)
                RowDivider()
                row("Loans", DBIcon.bank, "profile_menu_loans", .loans)
                RowDivider()
                row("Statements", DBIcon.statement, "profile_menu_statements", .statements)
                RowDivider()
                row("Disputes", DBIcon.warning, "profile_menu_disputes", .disputes(transactionId: nil))
                RowDivider()
                row("Settings", "gearshape", "profile_menu_settings", .settings)
                RowDivider()
                row("About", DBIcon.info, "profile_menu_about", .about)
            }
            .dbCard()

            Button {
                dismiss()
                app.signOut()
            } label: {
                Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
            }
            .buttonStyle(.dbSecondary)
            .padding(.top, 16)
            .accessibilityIdentifier("logoutButton")

            Spacer(minLength: 0)
        }
        .padding(DB.screenPadding)
        .background(DB.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }

    private func row(_ title: String, _ icon: String, _ id: String, _ route: Route) -> some View {
        Button {
            dismiss()
            // Open after the sheet is gone so the push lands on the visible stack.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { app.go(route) }
        } label: {
            HStack(spacing: 12) {
                IconBubble(systemName: icon, tone: .neutral, size: 36)
                Text(title).dbBody().fontWeight(.semibold)
                Spacer()
                Image(systemName: DBIcon.chevron).font(.system(size: 13, weight: .semibold)).foregroundColor(DB.onSurfaceVariant)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}
