// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRParsing
@testable import HFRNetwork
import Testing
@testable import HFRClient

/// #1424 through the flows: every public gated write asks `SessionRefreshFlow.checkBeforeWrite`, and one that fails drops
/// the session's confirmed check. The account session may only contact the loopback host, so each write leaves the gate
/// and fails before the network (`network(.invalidRequest)`). Cookie values are fake.
@Suite("Gated writes through the flows share the confirmed-check window (#1424)")
struct GatedWriteWindowTests {
    private let fixture = WindowFixture()

    /// Every public entry point of a gated write.
    enum EntryPoint: CaseIterable, Sendable {
        case addFavoriteByLink, addFavoriteFromLastMessage, removeFlag, removeFavoriteFromList, markUnread
        case vote, deletePrivateMessage, changeGroupMembers
    }

    /// Runs `entry` once in `session`, its check made by `refresh`; true when it failed.
    private func failed(_ entry: EntryPoint, in session: HFRSession, refresh: SessionRefreshFlow) async throws -> Bool {
        let flags = TopicFlagFlow(refresh: refresh)
        switch entry {
        case .addFavoriteByLink:
            return (try? await flags.addFavorite(link: try FlagCapture.requestURL("P03a"), in: session)) == nil
        case .addFavoriteFromLastMessage:
            return (try? await flags.addFavorite(FlagSessionGateTests.cuisine, fromLastMessageOfPage: 1, in: session)) == nil
        case .removeFlag:
            return (try? await flags.removeFlag(link: try FlagCapture.requestURL("P03n"), in: session)) == nil
        case .removeFavoriteFromList:
            return (try? await flags.removeFavoriteFromList(FlagSessionGateTests.cuisine, in: session)) == nil
        case .markUnread:
            return (try? await flags.markUnread(link: try FlagCapture.requestURL("W18"), in: session)) == nil
        case .vote:
            let poll = try PollVoteFlowTests.poll("R83-public-own-topic-poll-form-logged-in")
            return (try? await PollVoteFlow(refresh: refresh).vote(1, in: poll, session: session)) == nil
        case .deletePrivateMessage:
            let flow = DeletePrivateMessageFlow(refresh: refresh)
            return (try? await flow.delete(DeletePrivateMessageFlowTests.thread, in: session)) == nil
        case .changeGroupMembers:
            let html = try Capture.page(try #require(PostingCapture.forms["R127"]))
            let form = PostingForm(
                form: try HopFormParser.parse(html), layout: try HopFormParser.layout(html),
                pageURL: try PostingCapture.pageURL("R127"), session: session, seed: await session.hashCheckSeed()
            )
            let flow = GroupRosterFlow(refresh: refresh)
            return (try? await flow.changeMembers(to: ["user3", "user4"], text: "text", with: form, in: session)) == nil
        }
    }

    @Test("A public gated write that fails after a confirmed check makes the next write ask HFR again",
          arguments: EntryPoint.allCases)
    func failedWriteDropsTheWindow(entry: EntryPoint) async throws {
        let factory = ProbeFactory(try fixture.step(user: "user1"))
        let refresh = fixture.refresh(factory)
        let session = fixture.account("user1")
        #expect(try await failed(entry, in: session, refresh: refresh))
        // The write asked HFR and left the gate: only its failure can drop the window opened by that check.
        #expect(factory.probes.count == 1)
        fixture.clock.advance(by: 1)
        #expect(try await refresh.checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == 2)
    }

    @Test("Three favourites added within a minute cost one check and three writes")
    func flagBurstThroughTheFlow() async throws {
        let factory = ProbeFactory(try fixture.step(user: "user1"))
        let refresh = fixture.refresh(factory)
        let account = HFRSession(cookies: fixture.identity("user1"), hashCheck: "fake-token", now: fixture.start)
        let page = try FlagCapture.page("P03a")
        let writer = ScriptedFlagSession([page, page, page], hashCheck: "fake-token")
        let link = try FlagCapture.requestURL("P03a")
        for _ in 0..<3 {
            let check: SessionRefreshFlow.WriteCheck = { () async throws(NetworkError) -> SessionHealth in
                try await refresh.checkBeforeWrite(account)
            }
            _ = try await TopicFlagFlow().follow(.addFavorite, link: link, through: writer, after: check)
            fixture.clock.advance(by: 15)
        }
        #expect(factory.probes.count == 1)
        #expect(await writer.requests.count == 3)
    }
}
