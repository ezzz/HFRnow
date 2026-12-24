import Foundation
import HFRStorage
import UIKit

// Port of HFRswift/Swift/StaticInfoPageView.swift (StaticInfoPageKind, StaticHTMLWebView) @ 87fe0d1c. Differences: the credits
// text is SwiftHFR's own (CREDITS.md); legacy's theme colours (`ThemeUserColorStore.creditsCSS`, `Common.swift:632-649`) are in
// `static-page.css` with both themes in one sheet, `prefers-color-scheme` choosing: the app sets its theme on the window, so the page
// follows a change live with no script (GAP-151, #2036).
/// The two bundled static pages of the Plus tab (LOT-120): the credits and the forum charter.
enum StaticPage: CaseIterable, Hashable, Sendable {
    case credits
    case charter

    /// Navigation title (legacy `StaticInfoPageKind.title`).
    var title: String {
        switch self {
        case .credits: "Crédits"
        case .charter: "Charte du forum"
        }
    }

    /// Name of the bundled HTML file, without extension. Flat names: the app's resources share one folder.
    var resourceName: String {
        switch self {
        case .credits: "static-credits"
        case .charter: "static-charter"
        }
    }

    /// The page ready for a web view in the colours of `appearance`, or the "not found" body when a resource is missing (legacy
    /// "Fichier introuvable").
    func html(bundle: Bundle = .main, appearance: ThemeAppearance = .standard) -> String {
        guard let body = Self.text(of: resourceName, extension: "html", in: bundle),
              let style = Self.text(of: Self.styleName, extension: "css", in: bundle)
        else { return Self.missingPage }
        return Self.compose(body: body, style: Self.themeVariables(appearance) + style)
    }

    /// The dark theme's page and heading backgrounds, legacy's greys at « Luminosité du thème sombre » (`Common.swift:634-642`).
    static let darkPage = ThemeColor(red: 30.0 / 255, green: 31.0 / 255, blue: 33.0 / 255)
    static let darkHeading = ThemeColor(red: 36.0 / 255, green: 37.0 / 255, blue: 41.0 / 255)

    /// The two colours of `static-page.css` that a setting moves.
    static func themeVariables(_ appearance: ThemeAppearance) -> String {
        let (page, heading) = (appearance.adjustedDark(darkPage).cssRGB, appearance.adjustedDark(darkHeading).cssRGB)
        return ":root { --dark-page: \(page); --dark-heading: \(heading); }\n"
    }

    /// What shows behind the page, past its ends (`staticPageBackgroundUIColor`, `Common.swift:853-860`).
    static func background(_ appearance: ThemeAppearance) -> UIColor {
        let dark = appearance.adjustedDark(darkPage).uiColor
        return UIColor { $0.userInterfaceStyle == .dark ? dark : UIColor.systemGroupedBackground.resolvedColor(with: $0) }
    }

    /// `body` with `style` inserted before `</head>` (at the start when the page has no head).
    static func compose(body: String, style: String) -> String {
        let tag = "<style>\(style)</style>"
        guard body.contains("</head>") else { return tag + body }
        return body.replacing("</head>", with: tag + "</head>", maxReplacements: 1)
    }

    /// Name of the stylesheet shared by both pages.
    static let styleName = "static-page"

    /// Shown when a resource is missing from the bundle.
    static let missingPage = "<html><head><meta charset=\"utf-8\"></head><body><p>Page introuvable</p></body></html>"

    /// What tapping a link of a static page does: a browser, never the reader and never with the session.
    static func action(forLink url: URL, defaultBrowser: Bool) -> WebLinkAction {
        WebLinkAction(url: url, defaultBrowser: defaultBrowser)
    }

    private static func text(of name: String, extension fileExtension: String, in bundle: Bundle) -> String? {
        guard let url = bundle.url(forResource: name, withExtension: fileExtension) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}
