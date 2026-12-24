import Foundation

// Port of the tap on a posted picture @ 87fe0d1c: the `onClick` legacy writes on every picture, in a link or not
// (`HFRswift/Wrapped/LinkItem.m:172-181`; `display_images` is set to "yes" at each launch, `Classes/HFRplusAppDelegate.m:118-119`),
// which opens the viewer and returns false, so the link is never followed; and the script for a small thumbnail
// (`linkedViewerURLForImage`, `HFRswift/Swift/MessagesView.swift:1146-1220`). Differences: none (#2052; it replaces #912 and #1945).
/// What a tap on a posted picture opens: always the viewer, on the picture itself or, for a small thumbnail of `img3.super-h.fr`, on the
/// image its link names when it is the same file. `reader.js` sends the link of a small picture only (200 px at most).
enum ReaderPictureTap {
    /// Path extensions that make a link an image (legacy `imageExtensions`, `MessagesView.swift:1153-1164`).
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "bmp", "tif", "tiff", "heic", "heif"]
    /// The one host whose thumbnails are matched with their link (legacy `allowedHosts`, `:1152`).
    static let host = "img3.super-h.fr"

    /// The image `link` names when it is the full size of the thumbnail `shown`; nil otherwise. Both are on the same host, so the consent
    /// given for the picture covers it.
    static func linkedImage(shown: String?, link: String?) -> URL? {
        guard let shown = shown.flatMap(URL.init(string:)), let linked = link.flatMap(URL.init(string:)),
              imageExtensions.contains(linked.pathExtension.lowercased()),
              let file = identity(of: shown), file == identity(of: linked) else { return nil }
        return linked
    }

    /// The path of an image of the host without its `.th` marker, whatever its case (legacy `imageIdentity`, `:1185-1189`).
    private static func identity(of url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", url.host()?.lowercased() == host
        else { return nil }
        let path = url.path(percentEncoded: false).lowercased()
        let suffix = "." + url.pathExtension.lowercased()
        let stem = path.hasSuffix(suffix) ? String(path.dropLast(suffix.count)) : path
        return (stem.hasSuffix(".th") ? String(stem.dropLast(3)) : stem) + suffix
    }
}
