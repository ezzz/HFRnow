import Foundation
import Testing

/// Guards of `TopicReaderView`'s wiring that no model test reaches (a view is not instantiable in a unit test).
struct ReaderViewStructureTests {
    /// A followed link pushes a reader through this destination: without it `follow(_:)` stays stuck on `linkedReader`, later
    /// taps are ignored and the covered reader's cleanup never runs (a regression of #595's first push removed it). The
    /// destination is `LinkedReaderDestination` since #2017: on the reader itself, or on the column's stack (`ReaderColumnStack`).
    @Test func theReaderStillPresentsAFollowedLink() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Reader")
        let text = try String(contentsOf: folder.appending(path: "TopicReaderView.swift"), encoding: .utf8)
        let linked = try String(contentsOf: folder.appending(path: "LinkedReader.swift"), encoding: .utf8)
        #expect(text.contains(".modifier(LinkedReaderDestination(model: model"))
        #expect(linked.contains(".navigationDestination(item: LinkedReader.binding(of: model))"))
        #expect(text.contains(".sheet(item: $authorMenu.profile"))
        #expect(text.contains("ReaderAuthorMenuSheet(flow: authorMenu"))
    }
}
