import Foundation
@testable import SwiftHFR
import Testing

/// The order of a multi-quote's blocks (LOT-086).
struct MultiQuoteOrderTests {
    private func block(_ number: Int, _ text: String, tail: String = "\n\n") -> String {
        "[quotemsg=\(number),13,900001]\(text)[/quotemsg]" + tail
    }

    @Test func blocksComeOutInAscendingMessageOrder() {
        let served = block(30, "trois") + block(10, "un") + block(20, "deux")
        #expect(MultiQuoteOrder.topicOrder(served) == block(10, "un") + block(20, "deux") + block(30, "trois"))
    }

    @Test func anOrderedPrefillIsReturnedUnchanged() {
        let served = block(10, "un") + block(20, "deux", tail: "\n")
        #expect(MultiQuoteOrder.topicOrder(served) == served)
    }

    @Test func aSingleBlockAndATextWithoutBlocksAreUnchanged() {
        #expect(MultiQuoteOrder.topicOrder(block(10, "un")) == block(10, "un"))
        #expect(MultiQuoteOrder.topicOrder("rien à citer") == "rien à citer")
        #expect(MultiQuoteOrder.topicOrder("") == "")
    }

    @Test func aPrefillWithAnythingElseThanBlocksIsNeverRewritten() {
        let served = block(30, "trois") + "du texte entre\n" + block(10, "un")
        #expect(MultiQuoteOrder.topicOrder(served) == served)
        let trailing = block(30, "trois") + block(10, "un") + "après"
        #expect(MultiQuoteOrder.topicOrder(trailing) == trailing)
    }

    @Test func blocksAreMovedWholeWithTheirLineBreaksAndTags() {
        let one = "[QUOTEMSG=10,13,900001]ligne 1\r\nligne 2[/QUOTEMSG]\n\n"
        let two = block(5, "deux")
        #expect(MultiQuoteOrder.topicOrder(one + two) == two + one)
    }

    @Test func equalNumbersKeepTheirOrder() {
        let first = block(10, "a")
        let second = block(10, "b")
        #expect(MultiQuoteOrder.topicOrder(first + second) == first + second)
    }
}
