import HFRModels
@testable import SwiftHFR
import Testing

/// #1702: the reader's poll button tells an open vote from results only, as legacy (`PollView.swift:89-121` @ 87fe0d1c).
@MainActor
struct PollButtonStyleTests {
    nonisolated private static let votable = Poll(
        question: "Q ?", kind: .votable(options: [PollOption(id: 1, text: "Oui", fieldName: "reponse")], hiddenFields: [:])
    )
    nonisolated private static let results = Poll(
        question: "Q ?", kind: .results([PollResult(id: 1, label: "Oui", percentage: 100, voteCount: 1)])
    )

    @Test func aVotablePollIsTheFilledButtonWithItsLabels() {
        let style = PollButtonStyle(poll: Self.votable)
        #expect(style == .vote)
        #expect(style.isProminent)
        #expect(style.systemImage == "chart.bar.doc.horizontal.fill")
        #expect(style.accessibilityLabel == "Sondage, vote disponible")
        #expect(style.accessibilityHint == "Ouvre le sondage pour voter")
    }

    @Test func aResultsPollIsThePlainButtonWithItsLabels() {
        let style = PollButtonStyle(poll: Self.results)
        #expect(style == .results)
        #expect(!style.isProminent)
        #expect(style.systemImage == "chart.bar.doc.horizontal")
        #expect(style.accessibilityLabel == "Sondage, résultats")
        #expect(style.accessibilityHint == "Ouvre les résultats du sondage")
    }

    @Test(arguments: [PollButtonStyle.vote, .results])
    func theReadersButtonFollowsThePageAndTheComposer(expected: PollButtonStyle) async {
        let poll = expected == .vote ? Self.votable : Self.results
        let pages = FakeTopicPages { target in
            var page = readerPage(page: target.page)
            page.poll = poll
            return page
        }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), source: pages)
        #expect(reader.pollButtonStyle == nil, "no page yet")
        await reader.onAppear()
        #expect(reader.pollButtonStyle == expected)
        reader.composer(.reply, isOpen: true)
        #expect(reader.pollButtonStyle == nil)
        reader.composer(.reply, isOpen: false)
        #expect(reader.pollButtonStyle == expected)
    }

    @Test func aPageWithoutPollHasNoButton() async {
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), source: FakeTopicPages())
        await reader.onAppear()
        #expect(reader.pollButtonStyle == nil)
    }
}
