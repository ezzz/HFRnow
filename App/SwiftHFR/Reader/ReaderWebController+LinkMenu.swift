import Foundation
import HFRParsing
import UIKit
import WebKit

// Port of HFRswift/Swift/MessagesView.swift (WebView.Coordinator `contextMenuConfigurationForElement`, :1692-1730, and
// `imageURLForContextMenuElementInfo` / `saveImageToPhotoLibrary`, :2637-2665) and Common.swift (`MessageImageViewerURLResolver`,
// :2229-2272) @ 87fe0d1c. As legacy, a plain link gets WebKit's own menu with its preview (#2029) and only an image link the app's.
// Differences: « Save to Photos » is titled « Enregistrer dans Photos » (#615), the copy says « Lien copié », and an image address the
// policy blocks can only be copied.
// A picture that is not a link has no entry: WebKit gives the menu no image URL, and the reader's own images are `hfrreader:` ones.
/// The long-press menu of an image link in a message. The entries hand the address to the viewer, the cookie-less client or the
/// pasteboard; the link is never fetched with the session.
enum ReaderLinkMenu {
    /// One entry of the menu.
    enum Entry: Equatable, Sendable {
        /// The image behind the link, in the app's viewer (LOT-109), cookie-less like every reader image.
        case openImage
        /// Downloads the image behind the link (cookie-less) and adds it to Photos (add-only permission).
        case saveImage
        /// Puts the address on the pasteboard.
        case copy

        /// Label shown to the reader.
        var title: String {
            switch self {
            case .openImage: "Ouvrir l'image"
            case .saveImage: "Enregistrer dans Photos"
            case .copy: "Copier le lien"
            }
        }

        var symbol: String {
            switch self {
            case .openImage: "photo"
            case .saveImage: "square.and.arrow.down"
            case .copy: "doc.on.doc"
            }
        }
    }

    /// What the menu does outside the web view; tests replace it.
    struct Environment {
        var open: @MainActor (URL, _ universalLinksOnly: Bool) async -> Bool
        var copy: @MainActor (URL) -> Void
        /// Adds downloaded image bytes to the photo library.
        var savePhoto: @Sendable (Data) async throws(ImageSaveError) -> Void

        static let live = Environment(
            open: { url, universalOnly in
                await UIApplication.shared.open(url, options: universalOnly ? [.universalLinksOnly: true] : [:])
            },
            copy: { LinkClipboard.copy($0) },
            savePhoto: { data async throws(ImageSaveError) in try await PhotoLibrarySaver.save(data) }
        )
    }

    /// The entries for `url`: legacy's three for an image link, none for any other, whose menu is WebKit's.
    static func entries(for url: URL) -> [Entry] {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", namesImage(url) else { return [] }
        return isImageLink(url) ? [.openImage, .saveImage, .copy] : [.copy]
    }

    private static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "bmp", "tif", "tiff", "heic", "heif"]

    /// Legacy `MessageImageViewerURLResolver.isImageURL`: an image extension, or one of the rehost hosts whose links carry none.
    private static func namesImage(_ url: URL) -> Bool {
        if imageExtensions.contains(url.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) { return true }
        guard let host = url.host()?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
        return host == "reho.st" || host.hasSuffix(".reho.st") || host == "img3.super-h.fr" || host == "rehost.diberie.com"
    }

    /// An image link the app may fetch: a host policy C blocks gets no image entry.
    static func isImageLink(_ url: URL) -> Bool {
        if case .blocked = ImagePolicy.classify(url) { return false }
        return namesImage(url)
    }

    /// The sentence shown after "Enregistrer dans Photos": downloads the image of `url` through `fetcher` (cookie-less, the viewer's
    /// host rules: full size first, the shown address when the host serves no full size) and hands the bytes to `save`.
    static func saveImage(
        _ url: URL, fetcher: ReaderImageFetcher, save: @Sendable (Data) async throws(ImageSaveError) -> Void
    ) async -> String {
        // The user chose this image: its own host is consented to, a blocked one never enters the gallery.
        guard let image = ImageGallery.build(
            sources: [url.absoluteString], selected: 0, consented: [url.absoluteString], autoLoadsThirdParty: false
        ) else { return "Impossible d'enregistrer cette image." }
        let bytes = try? await fetcher.imagePreferringFullSize(
            at: image.shown, allowsThirdParty: image.allowsThirdParty, hostTable: .standard
        ).data
        guard let bytes else { return "Erreur réseau" }
        do throws(ImageSaveError) {
            try await save(bytes)
            return "Photo enregistrée"
        } catch {
            switch error {
            case .permissionDenied: return "Autorisez l'accès aux Photos pour enregistrer l'image."
            case .invalidImage: return "Impossible d'enregistrer cette image."
            case .system: return "L'enregistrement dans Photos a échoué."
            }
        }
    }
}

extension ReaderWebController {
    /// The app's menu of the link under the finger, or nil for WebKit's own: a plain link (with its preview), or no link at all. Under
    /// an open composer (#653) the menu is ours and empty.
    func linkMenuConfiguration(for url: URL?) -> UIContextMenuConfiguration? {
        guard let url else { return nil }
        let entries = ignoresPageTaps ? [] : ReaderLinkMenu.entries(for: url)
        guard ignoresPageTaps || !entries.isEmpty else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            UIMenu(title: "", children: entries.map { entry in
                UIAction(title: entry.title, image: UIImage(systemName: entry.symbol)) { _ in
                    self?.performLinkEntry(entry, url: url)
                }
            })
        }
    }

    /// Runs a menu entry. Internal so tests drive it without a long press.
    func performLinkEntry(_ entry: ReaderLinkMenu.Entry, url: URL) {
        switch entry {
        case .copy:
            // The full-size address (#1035), like the viewer's "Copier le lien" and legacy's `normalizedViewerURL`.
            linkMenuEnvironment.copy(ReaderLinkMenu.isImageLink(url) ? ImageGallery.fullSize(of: url) : url)
            // The toast is the visible confirmation and announces itself (#1547); the pasteboard write itself says nothing.
            events.notice(LinkClipboard.confirmation)
        case .openImage:
            openLinkedImage(url)
        case .saveImage:
            let fetcher = imageFetcher
            let save = linkMenuEnvironment.savePhoto
            Task { [weak self] in
                let message = await ReaderLinkMenu.saveImage(url, fetcher: fetcher, save: save)
                self?.events.notice(message) // shown as the reader's toast, which announces itself
            }
        }
    }

    /// A tap on a YouTube video link that `route(link:)` recognises (#1564): the YouTube app when it takes the link (universal links
    /// only), otherwise the browser Réglages chooses (in-app or default), through `events.link`. Opened over `https`, with its start time.
    func openVideoLink(_ video: YouTubeVideoLink) {
        let environment = linkMenuEnvironment
        Task { [weak self] in
            // Only the answer tells whether an app took the link.
            if await !environment.open(video.openURL, true) { self?.openInBrowserOfSettings(video.openURL) }
        }
    }

    /// The ordinary link route without the YouTube check, which already ran: no loop back into `route(link:)`.
    private func openInBrowserOfSettings(_ url: URL) {
        guard !ignoresPageTaps else { return }
        events.link(url)
    }

    /// Opens the viewer on the image of `url`; the viewer's own policy check (`ImageGallery`) refuses a blocked host.
    private func openLinkedImage(_ url: URL) {
        guard let image = ImageGallery.build(
            sources: [url.absoluteString], selected: 0, consented: [url.absoluteString], autoLoadsThirdParty: false
        ) else { return }
        events.image(image, document?.token ?? 0)
    }

    func webView(
        _ webView: WKWebView, contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo,
        completionHandler: @escaping @MainActor @Sendable (UIContextMenuConfiguration?) -> Void
    ) {
        completionHandler(linkMenuConfiguration(for: elementInfo.linkURL))
    }
}
