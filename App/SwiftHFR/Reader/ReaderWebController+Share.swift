import UIKit

// Port of HFRswift/Swift/MessagesView.swift (`presentShareSheet(for:in:)` and `closestViewController(from:)`, :2455-2475, :2668-2677)
// @ 87fe0d1c. Differences: none.
/// « Link » of the message menu: the system's share sheet with the message's permalink, in the reader and so in the filtered posts
/// (#2029). UIKit's controller, not `ShareLink`: only it leaves AirDrop out, as legacy.
enum MessageLinkShare {
    /// What is shared: the address as text, as legacy.
    static func items(for permalink: URL) -> [String] { [permalink.absoluteString] }

    /// The sheet; on an iPad its popover points at the middle of `view`, as legacy.
    @MainActor
    static func sheet(for permalink: URL, over view: UIView) -> UIActivityViewController {
        let sheet = UIActivityViewController(activityItems: items(for: permalink), applicationActivities: nil)
        sheet.excludedActivityTypes = [.airDrop]
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        return sheet
    }

    /// The view controller the page is in, from the web view up the responder chain.
    @MainActor
    static func owner(of view: UIView) -> UIViewController? {
        sequence(first: view as UIResponder, next: \.next).lazy.compactMap { $0 as? UIViewController }.first
    }
}

extension ReaderWebController {
    /// Opens the share sheet of `permalink` over the page; nothing while the page is in no window.
    func share(_ permalink: URL) {
        guard webView.window != nil, let owner = MessageLinkShare.owner(of: webView) else { return }
        let sheet = MessageLinkShare.sheet(for: permalink, over: webView)
        let report = events.sharing
        sheet.completionWithItemsHandler = { _, _, _, _ in report(false) }
        owner.present(sheet, animated: true) { report(true) }
    }
}
