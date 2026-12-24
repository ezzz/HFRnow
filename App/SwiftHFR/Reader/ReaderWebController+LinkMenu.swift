import Foundation
import HFRModels
import HFRParsing
import UIKit
import WebKit

// Port of HFRswift/Swift/MessagesView.swift (WebView.Coordinator `contextMenuConfigurationForElement`, :1692-1730, and
// `imageURLForContextMenuElementInfo` / `saveImageToPhotoLibrary`, :2637-2665) and Common.swift (`MessageImageViewerURLResolver`,
// :2229-2272) @ 87fe0d1c. Differences: a plain link has the app's own menu (#596), kept by the operator on 2026-12-24 (#2029), where
// legacy answers nil, which WebKit reads as « show no context menu » (`WKUIDelegate.h`): nothing at all. An image link has legacy's three
// entries; « Save to Photos » is titled « Enregistrer dans Photos » (#615), the copy says « Lien copié », and an image address the policy
// blocks can only be copied.
// A picture that is not a link has no entry: WebKit gives the menu no image URL, and the reader's own images are `hfrreader:` ones.
/// The long-press menu of a link in a message (#596). Nothing here requests a URL: the entries hand it to the app's tap routing
/// (`events.link`) or to the system, and the member's link is never fetched with the session.
enum ReaderLinkMenu {
    /// One entry of the menu.
    enum Entry: Equatable, Sendable {
        /// Same routing as a tap (`HFRLinkRoute`: forum in the app, the rest outside).
        case open
        /// Puts the URL on the pasteboard.
        case copy
        /// The image behind an image link, in the app's viewer (LOT-109), cookie-less like every reader image.
        case openImage
        /// Downloads the image behind an image link (cookie-less) and adds it to Photos (add-only permission).
        case saveImage
        /// `UIApplication.open`: iOS may still give a universal link to its app.
        case safari
        /// Universal links only, Safari when no app takes it. `provider` names a video host of LOT-035, nil otherwise.
        case app(provider: EmbedProvider?)

        /// Label shown to the reader.
        var title: String {
            switch self {
            case .open: "Ouvrir"
            case .copy: "Copier le lien"
            case .openImage: "Ouvrir l'image"
            case .saveImage: "Enregistrer dans Photos"
            case .safari: "Ouvrir dans Safari"
            case .app(let provider): provider.map { "Ouvrir dans \(TopicHTMLBuilder.providerName($0))" } ?? "Ouvrir dans l'app"
            }
        }

        var symbol: String {
            switch self {
            case .open: "arrow.up.right.square"
            case .copy: "doc.on.doc"
            case .openImage: "photo"
            case .saveImage: "square.and.arrow.down"
            case .safari: "safari"
            case .app: "arrow.up.forward.app"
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

    /// The entries for `url`: none unless it is an `http(s)` link. An image link gets legacy's three (#2029). A plain one
    /// gets the app's own menu, a kept difference: a forum link (topic, MP or profile) stays in the app, so it has no "app" entry; any
    /// other link has one, named for the video hosts the reader already recognises.
    static func entries(for url: URL) -> [Entry] {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return [] }
        if namesImage(url) { return isImageLink(url) ? [.openImage, .saveImage, .copy] : [.copy] }
        let entries: [Entry] = [.open, .copy, .safari]
        if isForumLink(url) { return entries }
        let provider = scheme == "https" ? MessageEmbedDetector.embed(for: url)?.provider : nil
        return entries + [.app(provider: provider)]
    }

    private static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "bmp", "tif", "tiff", "heic", "heif"]

    /// Legacy `MessageImageViewerURLResolver.isImageURL`: an image extension, or one of the rehost hosts whose links carry none.
    static func namesImage(_ url: URL) -> Bool {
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
            // Legacy's sentences (`MessagesView.swift:2650-2661` @ 87fe0d1c), so legacy's rule for the symbol (`ResultToastState`): it has
            // no « erreur » nor « impossible » in the refused access and the failed save, which show the ✓, as legacy (#2051).
            switch error {
            case .permissionDenied: return "Autorisez l'accès aux Photos pour enregistrer l'image."
            case .invalidImage: return "Impossible d'enregistrer cette image."
            case .system: return "L'enregistrement dans Photos a échoué."
            }
        }
    }

    private static func isForumLink(_ url: URL) -> Bool {
        if ReaderTarget(link: url.absoluteString) != nil { return true }
        if case .profile = HFRLinkRoute.route(for: url) { return true }
        return false
    }
}

extension ReaderWebController {
    /// The entries of a long-pressed link: none under an open composer (#653).
    func linkMenuEntries(for url: URL) -> [ReaderLinkMenu.Entry] {
        ignoresPageTaps ? [] : ReaderLinkMenu.entries(for: url)
    }

    /// The menu of the element under the finger, or nil for something that is not a link. A link that is not `http(s)`, and any link
    /// under an open composer, gets a menu without entries.
    func linkMenuConfiguration(for url: URL?) -> UIContextMenuConfiguration? {
        guard let url else { return nil }
        let entries = linkMenuEntries(for: url)
        // No preview provider: WebKit loads the destination of a link it previews, a request nobody consented to.
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            let actions = entries.map { entry in
                UIAction(title: entry.title, image: UIImage(systemName: entry.symbol)) { _ in
                    self?.performLinkEntry(entry, url: url)
                }
            }
            return UIMenu(title: ReaderLinkMenu.namesImage(url) ? "" : url.host() ?? "", children: actions)
        }
    }

    /// Runs a menu entry. Internal so tests drive it without a long press.
    func performLinkEntry(_ entry: ReaderLinkMenu.Entry, url: URL) {
        switch entry {
        case .open:
            events.link(url)
        case .copy:
            // An image link gives the full-size address (#1035), like the viewer's "Copier le lien"; any other link as posted.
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
        case .safari:
            let environment = linkMenuEnvironment
            Task { _ = await environment.open(url, false) }
        case .app:
            let environment = linkMenuEnvironment
            Task {
                // Only the answer tells whether an app took the link; none did, so Safari gets it (operator's wording).
                if await !environment.open(url, true) { _ = await environment.open(url, false) }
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

    /// Committing a (nonexistent) preview never navigates: the web view stays on the document.
    func webView(
        _ webView: WKWebView, contextMenuForElement elementInfo: WKContextMenuElementInfo,
        willCommitWithAnimator animator: any UIContextMenuInteractionCommitAnimating
    ) {
        animator.preferredCommitStyle = .dismiss
    }
}
