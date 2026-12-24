import HFRStorage
import SwiftUI
import WebKit

// Port of HFRswift/Swift/StaticInfoPageView.swift (StaticInfoPageView) @ 87fe0d1c. Differences: JavaScript off, a link opens
// through the app's browser rule (GAP-151, LOT-120 spec).
/// A bundled static page (credits, charter) in a web view that runs no script and never leaves the page.
struct StaticPageView: View {
    let page: StaticPage
    /// Where "Navigateur par défaut" is read, at the time of a tap.
    var store: any SettingsStore = UserDefaultsSettingsStore()
    /// Read once the page appears, not each time a parent's body is evaluated.
    @State private var html: String?
    @State private var external: ExternalLink?
    @Environment(\.openURL) private var openURL
    @Environment(\.themeAppearance) private var appearance

    /// A view of `page`.
    init(page: StaticPage, store: any SettingsStore = UserDefaultsSettingsStore()) {
        self.page = page
        self.store = store
    }

    var body: some View {
        Group {
            if let html {
                StaticPageWebView(html: html, background: StaticPage.background(appearance), onLink: open)
            } else {
                // A child must exist for `.task` to run.
                ProgressView()
            }
        }
        // Again when « Luminosité du thème sombre » changes; light and dark are the page's own media query.
        .task(id: appearance) { html = page.html(appearance: appearance) }
        .navigationTitle(page.title)
        .navigationBarTitleDisplayMode(.inline)
        .webLinkOpener($external)
    }

    private func open(_ url: URL) {
        StaticPage.action(forLink: url, defaultBrowser: store.value(for: SettingKey.opensLinksInDefaultBrowser))
            .open(in: $external, openURL: openURL)
    }
}

/// Hosts the `WKWebView`: no page script, legacy's page background behind it, links handed to `onLink`.
struct StaticPageWebView: UIViewRepresentable {
    let html: String
    var background = UIColor.systemGroupedBackground
    let onLink: (URL) -> Void

    /// The configuration of the page's web view: the page runs no script (the pages are static text).
    static func makeConfiguration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        return configuration
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView(frame: .zero, configuration: Self.makeConfiguration())
        webView.isOpaque = false
        webView.backgroundColor = background
        webView.scrollView.backgroundColor = background
        // #1120: a UIKit scroll view does not read SwiftUI's `scrollEdgeEffectStyle`: same soft top edge as every screen.
        webView.scrollView.topEdgeEffect.style = .soft
        webView.navigationDelegate = context.coordinator
        context.coordinator.onLink = onLink
        context.coordinator.loadedHTML = html
        webView.loadHTMLString(html, baseURL: nil)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.onLink = onLink
        webView.backgroundColor = background
        webView.scrollView.backgroundColor = background
        guard context.coordinator.loadedHTML != html else { return }
        context.coordinator.loadedHTML = html
        webView.loadHTMLString(html, baseURL: nil)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var onLink: (URL) -> Void = { _ in }
        var loadedHTML: String?

        func webView(
            _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            guard navigationAction.navigationType == .linkActivated else { return decisionHandler(.allow) }
            decisionHandler(.cancel)
            if let url = navigationAction.request.url { onLink(url) }
        }
    }
}
