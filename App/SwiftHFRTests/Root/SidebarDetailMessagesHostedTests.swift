import HFRModels
@testable import SwiftHFR
import Testing

/// #1533, in its own file: `SidebarDetailHostedTests` is at the file length limit.
extension SidebarDetailHostedTests {
    /// #1533 (#512 on Messages): after a link pushed a reader in the conversation column, choosing another conversation in the
    /// list shows that conversation alone, never under the pushed reader. The row tap is the list's selection binding
    /// (`MessageListView` writes `selected`).
    @Test func aConversationAfterAPushedReaderShowsTheNewConversation() async throws {
        let hosted = try host(initial: .tab(.messages))
        defer { hosted.window.isHidden = true }
        let (window, messages) = (hosted.window, hosted.root.messages)
        let first = messageThread(4242)
        messages.selected = first
        let reader = try #require(messages.reader(for: first))
        #expect(await settle(window) { reader.page != nil && stack(topped: "Sujet 4242 p1", in: window) != nil })
        reader.follow(ReaderTarget(source: .topic(TopicID(category: .privateMessages, topic: 4242)), page: 4))
        let linked = try #require(reader.linkedReader)
        #expect(await settle(window) { linked.page != nil && stack(topped: "Sujet 4242 p4", in: window)?.count == 2 })

        messages.selected = messageThread(4243)
        let shown = await settle(window) { stack(topped: "Sujet 4243 p1", in: window) == ["Sujet 4243 p1"] }
        #expect(shown, "\(stacks(in: window))")
        #expect(stack(topped: "Sujet 4242 p4", in: window) == nil, "the pushed reader is still on screen")
        #expect(reader.linkedReader == nil)
    }
}
