@testable import SwiftHFR
import HFRModels
import SwiftUI
import Testing
import UIKit

@MainActor
struct MessageRowCuesTests {
    @Test("VoiceOver says « Non lu » on an unread row, with no dot to carry it, before the group state")
    func unreadIsSpoken() {
        #expect(MessageRowView.accessibilityValue(of: thread(unread: true), isUnread: true, showsFlag: false) == "Non lu")
        #expect(MessageRowView.accessibilityValue(of: thread(unread: false), isUnread: false, showsFlag: false).isEmpty)
        let summary = TopicSummary(
            topicID: TopicID(category: .privateMessages, topic: 3_207_034), title: "subject",
            path: "/forum2.php?config=hfr.inc&cat=prive&post=3207034", starterOrInterlocutors: "Interlocuteurs multiples"
        )
        let group = PrivateMessageThread(summary: summary, unreadBy: [], isUnreadByOthers: false)
        #expect(MessageRowView.accessibilityValue(of: group, isUnread: true, showsFlag: true) == "Non lu, Conversation de groupe")
    }

    /// Legacy's `nonLuBadge` (`MPListView.swift:761-772` @ 87fe0d1c), read off the pixels: the capsule's flat part, between its edge
    /// and its text, is system grey, at half strength once the member has viewed the conversation.
    @Test("The « non lu » capsule is legacy's grey, at half opacity once viewed", arguments: [false, true])
    func capsuleFill(isViewed: Bool) throws {
        #expect(NonLuCapsule.fillOpacity(isViewed: false) == 1)
        #expect(NonLuCapsule.fillOpacity(isViewed: true) == 0.5)
        let row = NonLuCapsule(isViewed: isViewed).background(Color.white).environment(\.colorScheme, .light)
        let pixel = try #require(Self.leftEdgePixel(of: row))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor.systemGray.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
            .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let opacity: Double = isViewed ? 0.5 : 1
        for (drawn, grey) in zip(pixel, [red, green, blue].map { Double($0) }) {
            let overWhite: Double = grey * opacity + (1 - opacity)
            #expect(abs(drawn - overWhite) < 0.02)
        }
    }

    /// The sRGB components of the pixel 3 pt from the left edge, at mid-height: inside the capsule, before its text (6 pt).
    private static func leftEdgePixel(of view: some View) -> [Double]? {
        var components: [Double]?
        ImageRenderer(content: view).render(rasterizationScale: 1) { size, draw in
            let width = Int(size.width.rounded(.up)), height = Int(size.height.rounded(.up))
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            bytes.withUnsafeMutableBytes { buffer in
                guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ) else { return }
                draw(context)
            }
            let start = (height / 2 * width + 3) * 4
            guard bytes.count > start + 2 else { return }
            components = (0..<3).map { Double(bytes[start + $0]) / 255 }
        }
        return components
    }

    private func thread(unread: Bool, unreadBy: [String] = [], marked: Bool = false) -> PrivateMessageThread {
        let summary = TopicSummary(
            topicID: TopicID(category: .privateMessages, topic: 3_207_033),
            title: "subject",
            path: "/forum2.php?config=hfr.inc&cat=prive&post=3207033",
            readState: unread ? .unread : .read
        )
        return PrivateMessageThread(summary: summary, unreadBy: unreadBy, isUnreadByOthers: marked)
    }

    @Test("The \"non lu\" capsule follows the correspondent's state only, with its label")
    func unreadByOthersLabel() {
        #expect(MessageRowView.unreadByLabel(thread(unread: true)) == nil)
        #expect(MessageRowView.unreadByLabel(thread(unread: false, marked: true)) == "Non lu par le destinataire")
        #expect(MessageRowView.unreadByLabel(thread(unread: true, unreadBy: ["user1", "user2"])) == "Non lu par user1, user2")
    }
}
