import Foundation
import Testing

/// #1554: the root's reader filter is wired in each place a missing line would silently hide the entry or leave it on
/// `FilteredPostsServices.unavailable` (« Filtre impossible » everywhere). Pure-helper tests cannot see these lines.
struct ReaderFilterWiringSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static func text(_ file: String) throws -> String {
        try String(contentsOf: appSources.appending(path: file), encoding: .utf8)
    }

    /// The tab bar and the sidebar both give their readers the filter and show its banner, sheet and alert.
    @Test(arguments: ["Root/RootTabsView.swift", "Root/RootSidebarView.swift"])
    func eachRootProvidesAndPresentsTheReaderFilter(file: String) throws {
        let source = try Self.text(file)
        #expect(source.contains(".environment(\\.readerFiltering, model.readerFiltering)"))
        #expect(source.contains(".filteredPosts(model.readerFiltering, reader: environment.reader)"))
    }

    /// The live root's filter runs on the environment's services, not the default's `.unavailable`.
    @Test func theLiveRootsFilterUsesTheEnvironmentsServices() throws {
        #expect(try Self.text("Root/RootModel.swift").contains("readerFiltering: FilteredPostsModel(services: environment.filteredPosts)"))
    }

    /// The shared reader asks the entry, so every host without a start of its own gets it.
    @Test func theSharedReaderAsksTheEntry() throws {
        let source = try Self.text("Reader/TopicReaderView.swift")
        #expect(source.contains("@Environment(\\.readerFiltering)"))
        #expect(source.contains("ReaderFilterEntry.action("))
    }
}
