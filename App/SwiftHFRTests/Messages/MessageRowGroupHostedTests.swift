import Foundation
import HFRModels
import HFRParsing
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1158: VoiceOver hears that a row is a group, through the real row (combined element, icon hidden): « Interlocuteurs multiples » in
/// its text, or « Conversation de groupe » when the flag takes that place (#2054).
@MainActor
@Suite(.serialized)
struct MessageRowGroupHostedTests {
    private static let listURL = "https://forum.hardware.fr/forum1.php?config=hfr.inc&cat=prive&page=1"

    private func rows() throws -> [PrivateMessageThread] {
        let body = try LiveTopicPageSourceTests.capture("R13u1-mp-list-recipient-unread.html")
        return try PrivateMessageListParser.parse(try #require(String(data: body, encoding: .utf8)), pageURL: Self.listURL).threads
    }

    /// The label and the value of every element of the hosted row whose label holds the row's title.
    private func spoken(of thread: PrivateMessageThread, flagLabel: String? = nil) async throws -> [String] {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 400)
        let list = List { MessageRowView(thread: thread, isUnread: false, flagLabel: flagLabel) }.listStyle(.plain)
        window.rootViewController = UIHostingController(rootView: list)
        window.isHidden = false
        defer { window.isHidden = true }
        let title = thread.summary.displayTitle
        var found: [NSObject] = []
        await until(every: .milliseconds(50)) {
            window.layoutIfNeeded()
            found = HostedAccessibility.elements(under: window).filter { $0.accessibilityLabel?.contains(title) == true }
            return !found.isEmpty
        }
        try #require(!found.isEmpty, "the row is not in the accessibility tree")
        return found.map { "\($0.accessibilityLabel ?? "") | \($0.accessibilityValue ?? "")" }
    }

    @Test(.timeLimit(.minutes(1)))
    func aGroupRowIsSpokenAsAGroupAndAOneToOneRowIsNot() async throws {
        let threads = try rows()
        let group = try #require(threads.first { $0.isGroup })
        let single = try #require(threads.first { !$0.isGroup })
        let plain = try await spoken(of: group), flagged = try await spoken(of: group, flagLabel: "⚑ 2 / 3")
        let alone = try await spoken(of: single)
        #expect(plain.contains { $0.contains("Interlocuteurs multiples") } && !plain.contains { $0.contains("Conversation de groupe") })
        #expect(flagged.contains { $0.contains("Page 2 sur 3") && $0.contains("Conversation de groupe") }, "\(flagged)")
        #expect(!alone.contains { $0.contains("Interlocuteurs multiples") || $0.contains("Conversation de groupe") })
    }
}
