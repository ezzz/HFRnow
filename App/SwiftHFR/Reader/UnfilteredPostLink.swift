import Foundation

// Port of HFRswift/Wrapped/LinkItem.m:243-250 (`filteredpostlink`) @ 87fe0d1c.
/// The way from a filtered post to the same post in its topic (#1701).
struct UnfilteredPostLink: Equatable, Sendable {
    /// The topic page the post was read on, with its `#t<numreponse>` anchor.
    let url: URL
    /// That page.
    let page: Int

    /// Legacy's words.
    var title: String { "Voir dans le sujet non filtré - page \(page)" }
}
