//
//  SettingsView.swift
//  Digital Bank
//
//  Settings (display currency, server URLs, demo data, version, sign out) and About.
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var money = MoneyFormat.shared

    @State private var busy = false
    @State private var confirmCreate = false
    @State private var confirmDelete = false

    var body: some View {
        ScreenScroll {
            SectionHeader(title: "Display currency").padding(.top, 0)
            Text("Balances are kept in USD; amounts are shown and entered in this currency (also used on the web).")
                .dbCaption().padding(.bottom, 8)
            if money.available.isEmpty {
                Text("No currencies available").dbCaption()
            } else {
                RowsCard {
                    ForEach(Array(money.available.enumerated()), id: \.offset) { index, currency in
                        if index > 0 { RowDivider() }
                        Button { select(currency) } label: {
                            HStack(spacing: 12) {
                                Text(currency.flagEmoji ?? "🏳️").font(.system(size: 24))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(currency.label) (\(currency.code))").dbBody()
                                    Text("\(currency.code) · \(currency.symbol)").dbCaption()
                                }
                                Spacer()
                                if currency.code == money.current.code {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(DB.primary)
                                }
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(currency.code == money.current.code ? "\(currency.label) (\(currency.code)), selected" : "\(currency.label) (\(currency.code))")
                        .accessibilityIdentifier("currency_\(currency.code)")
                    }
                }
            }

            SectionHeader(title: "Server")
            RowsCard {
                Button { app.open(.serverUrls) } label: {
                    ListRow(title: "Server URLs", subtitle: AppConfig.baseURL, icon: DBIcon.server, tone: .neutral, showChevron: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings_server_urls")
            }

            SectionHeader(title: "Demo data")
            RowsCard {
                Button { confirmCreate = true } label: {
                    ListRow(title: "Create demo data", subtitle: "Rebuild accounts, transactions and feature data", icon: DBIcon.addCircle, tone: .success)
                }
                .buttonStyle(.plain).disabled(busy)
                .accessibilityIdentifier("settings_create_data")
                RowDivider()
                Button { confirmDelete = true } label: {
                    ListRow(title: "Delete my data", subtitle: "Remove your accounts and feature data", icon: DBIcon.delete, tone: .danger)
                }
                .buttonStyle(.plain).disabled(busy)
                .accessibilityIdentifier("settings_delete_data")
            }

            SectionHeader(title: "About")
            RowsCard {
                ListRow(title: "App version", subtitle: "\(AppConfig.appVersion) (build \(AppConfig.buildNumber))", icon: DBIcon.info, tone: .neutral)
                    .accessibilityIdentifier("settings_app_version")
            }

            Button("Sign out") { app.signOut() }
                .buttonStyle(.dbSecondary)
                .padding(.top, 24)
                .accessibilityIdentifier("settings_sign_out")
        }
        .shellBar("Settings")
        .task { await money.refresh() }
        .alert("Create demo data", isPresented: $confirmCreate) {
            Button("Continue", role: .destructive) { createData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This replaces your accounts and activity with a fresh demo data set. Continue?")
        }
        .alert("Delete my data", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { deleteData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes your accounts, transactions and feature data. Continue?")
        }
    }

    private func select(_ currency: DisplayCurrency) {
        guard currency.code != money.current.code else { return }
        Task {
            switch await money.saveSelection(currency.code) {
            case .success: app.showToast("Amounts are now shown in \(currency.code)")
            case .failure(let error): app.report(error)
            }
        }
    }

    private func createData() {
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.createDemoData() {
            case .success:
                app.showToast("Demo data created")
                app.dataVersion += 1
            case .failure(let error): app.report(error)
            }
        }
    }

    private func deleteData() {
        busy = true
        Task {
            defer { busy = false }
            switch await Bank.deleteMyData() {
            case .success:
                app.showToast("Your data was deleted")
                app.dataVersion += 1
            case .failure(let error): app.report(error)
            }
        }
    }
}

struct AboutView: View {
    var body: some View {
        ScreenScroll {
            VStack(spacing: 12) {
                Image("dblogo").resizable().scaledToFit().frame(height: 72).padding(.top, 24).accessibilityHidden(true)
                Text("Digital Bank").font(.system(size: 24, weight: .bold)).foregroundColor(DB.onSurface)
                Text("A demo banking app for test automation with Perfecto and BlazeMeter.")
                    .dbCaption().multilineTextAlignment(.center)
                    .accessibilityIdentifier("about_tagline")
                Text("Version \(AppConfig.appVersion)").dbBody().accessibilityIdentifier("about_version")
                Text("Bank API: \(AppConfig.baseURL)").dbCaption().accessibilityIdentifier("about_server")
                DemoDisclaimer().padding(.top, 16)
            }
            .frame(maxWidth: .infinity)
        }
        .shellBar("About")
    }
}
