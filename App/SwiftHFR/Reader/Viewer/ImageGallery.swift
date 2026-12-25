import Foundation
import HFRNetwork

// Port of HFRswift/Swift/MessagesView.swift (`normalizeImageViewerURL`, `:3298-3312`; `PhotoViewerDestination`, `:2567`) @ 2440d79.
// Differences: what may be requested is decided here by policy C, never by the page.

/// One image of the viewer: what the page showed and what the viewer asks for.
struct GalleryImage: Equatable, Sendable, Identifiable {
    /// The `src` the page showed (a thumbnail on rehost hosts); the fallback when the full-size URL fails.
    let shown: URL
    /// The full-size URL from the host table (LOT-056), equal to `shown` for a host without a rewrite rule.
    let full: URL
    /// Whether a redirect of this image may reach a third party (it is one, or the setting loads third parties anyway).
    let allowsThirdParty: Bool

    var id: URL { shown }
}

/// Which image of a document the viewer may show, from the list the page reported (LOT-109).
enum ImageGallery {
    /// The full-size address of `url` (#1035): the host table's rewrite of a thumbnail, `url` itself for a host
    /// without a rule. The consent the user gave covers the picture's own host: a rewrite that changes the host or the origin is
    /// ignored. The one place that decides it, for the viewer and the long-press menu; the page
    /// shows every picture as posted (#2052).
    static func fullSize(of url: URL, hosts: ImageHostTable = .standard) -> URL {
        let full = hosts.fullSizeURL(for: url)
        let sameHost = full.host()?.lowercased() == url.host()?.lowercased()
        return ImagePolicy.classify(full) == ImagePolicy.classify(url) && sameHost ? full : url
    }

    /// The image the viewer opens for the picture at `selected` among `sources`, or nil when it is not allowed.
    ///
    /// The page's list is a claim, not an authority: the picture is opened only when the policy would let the reader load it
    /// by itself now: a forum image, or a third-party image the user already consented to (or that the setting loads anyway).
    /// One picture per viewer, as legacy (`FullScreenPhotoViewer(url:)`, `MessagesView.swift:6660` @ 87fe0d1c).
    static func build(
        sources: [String], selected: Int, consented: Set<String>, autoLoadsThirdParty: Bool,
        linked: URL? = nil, hosts: ImageHostTable = .standard
    ) -> GalleryImage? {
        guard sources.indices.contains(selected) else { return nil }
        let text = sources[selected]
        guard let url = URL(string: text) else { return nil }
        let origin = ImagePolicy.classify(url)
        switch origin {
        case .blocked: return nil
        case .thirdParty where !(autoLoadsThirdParty || consented.contains(text)): return nil
        case .forum, .thirdParty: break
        }
        // The link of a small thumbnail, already matched with it (`ReaderPictureTap`): same host, same consent.
        let full = fullSize(of: linked ?? url, hosts: hosts)
        return GalleryImage(shown: url, full: full, allowsThirdParty: origin == .thirdParty || autoLoadsThirdParty)
    }
}
