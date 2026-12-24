import Foundation
import WebKit

// Port of HFRswift/Swift/MessagesView.swift (`PhotoViewerImageFormat.isSVG`, `:6788-6801`; `ZoomingImageContainerView.display(svgData:)`,
// `:7075-7120`) @ 87fe0d1c. Differences: a Content Security Policy and an ephemeral data store, where legacy relied on the
// `<img>` and the disabled JavaScript alone.
/// An SVG of the viewer (#678): how it is recognised, and the page that shows it. ImageIO does not decode SVG, so WebKit draws it.
///
/// The file is untrusted. It is never a document of its own: it is the `data:` source of an `<img>`, which WebKit draws with no script,
/// no external resource and no link. The page's policy allows that source and its own style only, and `ViewerSVGWebView` runs no
/// script and follows no navigation.
enum ViewerSVG {
    /// The image as the viewer's page shows it, nothing else: no remote load whatever the file holds.
    static let contentSecurityPolicy = "default-src 'none'; img-src data:; style-src 'unsafe-inline'; form-action 'none'; base-uri 'none'"

    /// True for the SVG MIME type, or for bytes that start as an SVG file whatever `image/*` type the host sent.
    static func isSVG(data: Data, mimeType: String) -> Bool {
        if mimeType.lowercased() == "image/svg+xml" { return true }
        // Lossy on purpose: the 4096th byte can cut a character in two.
        // swiftlint:disable:next optional_data_string_conversion
        let start = String(decoding: data.prefix(4096), as: UTF8.self).replacing("\u{FEFF}", with: "")
        return start.prefixMatch(of: /\s*(?:<\?xml[^>]*>\s*)?<svg(?:\s|\/|>)/.ignoresCase()) != nil
    }

    /// The page around the image: legacy's, black, the image fitted to the screen, up to 7.5 times bigger with a pinch. The file goes in as
    /// base64, so nothing in it can close the attribute.
    static func page(for data: Data) -> String {
        """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(contentSecurityPolicy)">
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=7.5, user-scalable=yes">
        <style>html, body { margin: 0; width: 100%; height: 100%; background: black; }
        img { display: block; width: 100%; height: 100%; object-fit: contain; }</style>
        </head><body><img alt="Image" src="data:image/svg+xml;base64,\(data.base64EncodedString())"></body></html>
        """
    }

    /// No page script, and nothing kept: no cookie, no cache.
    @MainActor static func makeConfiguration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        return configuration
    }
}
