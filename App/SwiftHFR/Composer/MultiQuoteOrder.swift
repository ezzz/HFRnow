import Foundation

/// The order of the blocks of a multi-quote prefill (LOT-086, "quote order = topic order").
enum MultiQuoteOrder {
    private static var blockPattern: Regex<(Substring, Substring)> {
        /\[quotemsg=([0-9]+),[0-9]+,[0-9]+\][\s\S]*?\[\/quotemsg\][ \t\r\n]*/.ignoresCase()
    }

    /// `prefill` with its `[quotemsg=<numreponse>,…]…[/quotemsg]` blocks by ascending message number (a topic's order),
    /// whole and as served, ties kept in their order. A prefill that holds anything but quote blocks, or has fewer than two,
    /// is returned unchanged: the app never rewrites what HFR wrote (HFR-PROTOCOL §4). The captured composers (`R42`,
    /// `R47c`) list their blocks by ascending number already; what HFR does with another cookie order is pending capture.
    static func topicOrder(_ prefill: String) -> String {
        let blocks = prefill.matches(of: blockPattern)
        guard blocks.count > 1 else { return prefill }
        let texts = blocks.map { String($0.output.0) }
        guard texts.joined() == String(prefill.drop(while: \.isWhitespace)) else { return prefill }
        let numbers = blocks.map { Int($0.output.1) ?? Int.max }
        let sorted = texts.indices.sorted { numbers[$0] != numbers[$1] ? numbers[$0] < numbers[$1] : $0 < $1 }
        return sorted.map { texts[$0] }.joined()
    }
}
