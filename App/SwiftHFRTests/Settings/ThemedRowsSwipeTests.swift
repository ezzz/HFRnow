@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1462: `ThemedRows` and `ThemedSection` rebuild their rows through `Group(subviews:)`. A row's own `swipeActions` and a
/// `ForEach`'s `onDelete` must survive that (the liste noire editor, the accounts, the image history, the offline topics). The swipe
/// reaches VoiceOver as custom actions of the row on iOS 27; on iOS 26 SwiftUI's accessibility tree holds none, for a plain row either
/// (measured on 26.5, #1740), so the tests ask the list's layout for the row's swipe, as UIKit does when a finger pulls the row.
/// `onDelete` shows one delete control per row in edit mode.
@MainActor
@Suite(.serialized)
struct ThemedRowsSwipeTests {
    private static let rows = 3

    /// The rows the test draws, each in a `Section`.
    private enum Variant {
        /// A row's `swipeActions` inside `ThemedRows` (the offline topics).
        case swipeInThemedRows
        /// The same inside a `ThemedSection` (the accounts, the image history).
        case swipeInThemedSection
        /// A `ForEach`'s `onDelete` inside `ThemedRows` (the liste noire editor).
        case onDeleteInThemedRows
        /// The same inside a `ThemedSection`.
        case onDeleteInThemedSection
    }

    private struct Root: View {
        let variant: Variant
        var editMode = EditMode.active
        var body: some View {
            List {
                switch variant {
                case .swipeInThemedRows:
                    Section { ThemedRows { ForEach(0..<ThemedRowsSwipeTests.rows, id: \.self) { swiping($0) } } }
                case .swipeInThemedSection:
                    ThemedSection("S") { ForEach(0..<ThemedRowsSwipeTests.rows, id: \.self) { swiping($0) } }
                case .onDeleteInThemedRows:
                    Section {
                        ThemedRows { ForEach(0..<ThemedRowsSwipeTests.rows, id: \.self) { plain($0) }.onDelete { _ in } }
                    }
                case .onDeleteInThemedSection:
                    ThemedSection("S") { ForEach(0..<ThemedRowsSwipeTests.rows, id: \.self) { plain($0) }.onDelete { _ in } }
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(editMode))
        }

        private func plain(_ index: Int) -> some View { Text(verbatim: "row \(index)") }

        private func swiping(_ index: Int) -> some View {
            plain(index).swipeActions { Button("Retirer", role: .destructive) {} }
        }
    }

    /// The accessibility elements of the variant's list (edit mode on, so an `onDelete` shows its controls), read again until
    /// `ready` holds for them or the deadline passes, and returned as last read. A fixed 1.2 s wait read the tree before a
    /// loaded simulator had built the rows (#1526); a passing test returns as soon as its condition holds.
    private func nodes(_ variant: Variant, until ready: ([NSObject]) -> Bool) async throws -> [NSObject] {
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.rootViewController = UIHostingController(rootView: Root(variant: variant))
        window.isHidden = false
        HostedAccessibility.beginAutomation()
        defer {
            HostedAccessibility.endAutomation()
            window.isHidden = true
        }
        var read: [NSObject] = []
        await until(every: .milliseconds(100), timeout: .seconds(60)) {
            read = HostedAccessibility.elements(under: window)
            return ready(read)
        }
        return read
    }

    private static func actionRows(in nodes: [NSObject]) -> Int {
        (0..<rows).filter { index in
            nodes.contains { node in
                (node.accessibilityLabel ?? "").contains("row \(index)") && node.accessibilityCustomActions?.isEmpty == false
            }
        }.count
    }

    private static func deleteRows(in nodes: [NSObject]) -> (count: Int, labels: [String]) {
        let labels = nodes.compactMap(\.accessibilityLabel).filter { !$0.isEmpty }
        let found = (0..<rows).filter { index in
            labels.contains { $0.contains("row \(index)") && ($0.lowercased().contains("supprimer") || $0.lowercased().contains("delete")) }
        }
        return (found.count, labels)
    }

    private static func collectionView(in view: UIView) -> UICollectionView? {
        view as? UICollectionView ?? view.subviews.lazy.compactMap { collectionView(in: $0) }.first
    }

    /// The titles of the trailing swipe buttons of each row, as the list's layout gives them to UIKit. A private method: an iOS 26
    /// update that drops it makes the test fail.
    private static func trailingSwipes(of list: UICollectionView) throws -> [[String?]] {
        let layout = list.collectionViewLayout
        let selector = Selector(("_trailingSwipeActionsConfigurationForIndexPath:"))
        try #require(layout.responds(to: selector), "\(type(of: layout)) has no \(selector)")
        return (0..<list.numberOfSections).flatMap { section in
            (0..<list.numberOfItems(inSection: section)).map { item in
                let made = layout.perform(selector, with: IndexPath(item: item, section: section))?.takeUnretainedValue()
                return (made as? UISwipeActionsConfiguration)?.actions.map(\.title) ?? []
            }
        }
    }

    /// The rows of the variant's list that UIKit can swipe to « Retirer » (iOS 26), read until there are `rows` or the deadline passes.
    private func swipeableRows(_ variant: Variant) async throws -> Int {
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.rootViewController = UIHostingController(rootView: Root(variant: variant, editMode: .inactive))
        window.isHidden = false
        defer { window.isHidden = true }
        var list: UICollectionView?
        await until(every: .milliseconds(100)) {
            window.layoutIfNeeded()
            list = Self.collectionView(in: window)
            return list?.visibleCells.count ?? 0 >= Self.rows
        }
        return try Self.trailingSwipes(of: #require(list, "no list")).count { $0 == ["Retirer"] }
    }

    /// How many of the rows keep their swipe: their custom action in the accessibility tree (iOS 27), or the swipe itself (iOS 26).
    private func rowsWithActions(_ variant: Variant) async throws -> Int {
        guard #available(iOS 27, *) else { return try await swipeableRows(variant) }
        return Self.actionRows(in: try await nodes(variant) { Self.actionRows(in: $0) == Self.rows })
    }

    /// How many rows have a delete control (the label « Supprimer, row 0 » of the French UI, or « Delete, row 0 »).
    private func rowsWithDeleteControl(_ variant: Variant) async throws -> (count: Int, labels: [String]) {
        Self.deleteRows(in: try await nodes(variant) { Self.deleteRows(in: $0).count == Self.rows })
    }

    @Test func aRowsOwnSwipeSurvivesThemedRows() async throws {
        #expect(try await rowsWithActions(.swipeInThemedRows) == Self.rows)
    }

    @Test func aRowsOwnSwipeSurvivesThemedSection() async throws {
        #expect(try await rowsWithActions(.swipeInThemedSection) == Self.rows)
    }

    @Test func aForEachsOnDeleteSurvivesThemedRows() async throws {
        let result = try await rowsWithDeleteControl(.onDeleteInThemedRows)
        #expect(result.count == Self.rows, "labels \(result.labels)")
    }

    @Test func aForEachsOnDeleteSurvivesThemedSection() async throws {
        let result = try await rowsWithDeleteControl(.onDeleteInThemedSection)
        #expect(result.count == Self.rows, "labels \(result.labels)")
    }
}
