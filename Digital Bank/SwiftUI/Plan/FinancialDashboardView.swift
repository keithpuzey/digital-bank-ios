//
//  FinancialDashboardView.swift
//  Digital Bank
//
//  Financial dashboard: the web page {homeUrl}/financedashboard.html in a WKWebView.
//

import SwiftUI
import WebKit

struct FinancialDashboardView: View {
    @State private var loading = true

    var body: some View {
        ZStack {
            DB.background.ignoresSafeArea()
            if let url = URL(string: AppConfig.homeURL + "/financedashboard.html") {
                DashboardWebView(url: url, loading: $loading)
                    .accessibilityIdentifier("dashboard_webview")
            }
            if loading {
                ProgressView().accessibilityIdentifier("dashboard_progress")
            }
        }
        .shellBar("Financial dashboard")
    }
}

struct DashboardWebView: UIViewRepresentable {
    let url: URL
    @Binding var loading: Bool

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView(frame: .zero)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(loading: $loading) }

    final class Coordinator: NSObject, WKNavigationDelegate {
        @Binding var loading: Bool
        init(loading: Binding<Bool>) { _loading = loading }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loading = false }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { loading = false }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { loading = false }
    }
}
