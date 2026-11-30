@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1462: `ThemedRows` and `ThemedSection` rebuild their rows through `Group(subviews:)`. A row's own `swipeActions` and a
/// `ForEach`'s `onDelete` must survive that (the liste noire editor, the accounts, the image history, the offline topics). The swipe
/// reaches VoiceOver as custom actions of the row; `onDelete` shows one delete control per row in edit mode: these tests read both.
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
            .environment(\.editMode, .constant(.active))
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

    /// How many of the rows expose a custom action (their swipe) to the accessibility tree.
    private func rowsWithActions(_ variant: Variant) async throws -> Int {
        Self.actionRows(in: try await nodes(variant) { Self.actionRows(in: $0) == Self.rows })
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
