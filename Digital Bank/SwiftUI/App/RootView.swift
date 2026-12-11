//
//  RootView.swift
//  Digital Bank
//
//  Root of the SwiftUI app: signed-out flow (login / registration / PIN) or the signed-in shell.
//

import SwiftUI

struct RootView: View {
    @StateObject private var app = AppState()

    var body: some View {
        ZStack {
            if app.isSignedIn {
                MainShell()
                    .transition(.opacity)
            } else {
                AuthFlow()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: app.isSignedIn)
        .overlay(alignment: .bottom) { ToastView(message: app.toast) }
        .environmentObject(app)
        .tint(DB.primary)
    }
}

/// Snackbar-style message.
struct ToastView: View {
    let message: ToastMessage?

    var body: some View {
        if let message = message {
            Text(message.text)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color.white)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color(hex: 0x1F2A44))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.bottom, 80)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityIdentifier("snackbar_text")
                .id(message.id)
        }
    }
}
