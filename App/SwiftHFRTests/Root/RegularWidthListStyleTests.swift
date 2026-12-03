import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1073, #648: in the regular-width iPad root, Favoris (the topic list) shows the rounded block of Catégories and Messages on
/// the same column background. Left on the automatic style, the topic list was a plain list there (white column, no block)
/// while the two others are inset-grouped (grey column, white block); on an iPhone the automatic style is that block already.
@MainActor
@Suite(.serialized)
struct RegularWidthListStyleTests {
    private func rootModel(
        favorites topics: [TopicSummary] = [topicSummary(1)], messages: FakePrivateMessages = FakePrivateMessages()
    ) -> RootModel {
        let data = FakeDataSource()
        data.forumHandler = {
            ForumListPage(forums: [ForumCategory(categoryID: .forum(13), title: "Discussions", path: "/hfr/Discussions/liste_sujet-1.htm")])
        }
        data.favoritesHandler = { _ in
            FavoritesPage(sections: [
                FavoriteSection(forum: ForumLink(title: "Discussions", path: "/d"), categoryID: .forum(13), topics: topics)
            ])
        }
        let forums = ForumListModel(dataSource: data)
        return RootModel(
            forums: forums,
            categories: NavigationModel(dataSource: data, forums: forums, sessionIsLoggedIn: { true }),
            favorites: NavigationModel(
                dataSource: data, forums: forums, sessionIsLoggedIn: { true }, startupSource: .favorites,
                favorites: FavoritesOptionsModel(settings: InMemorySettingsStore())
            ),
            messages: MessageListModel(source: messages, isLoggedIn: { true }),
            store: InMemorySettingsStore(), initial: .tab(.categories)
        )
    }

    /// The colour of the window at `point`, light appearance.
    private func colour(of window: UIWindow, at point: CGPoint) -> [UInt8] {
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        guard let cgImage = image.cgImage else { return [] }
        var pixel = [UInt8](repeating: 0, count: 4)
        let drawn = pixel.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(cgImage, in: CGRect(x: -point.x, y: point.y - CGFloat(cgImage.height) + 1,
                                             width: CGFloat(cgImage.width), height: CGFloat(cgImage.height)))
            return true
        }
        return drawn ? Array(pixel.prefix(3)) : []
    }

    /// Every collection view under `view`, `view` included.
    private func collectionViews(in view: UIView) -> [UICollectionView] {
        ((view as? UICollectionView).map { [$0] } ?? []) + view.subviews.flatMap(collectionViews(in:))
    }

    /// The content column's list: the widest one (the sidebar's is narrower).
    private func contentList(in view: UIView) -> UICollectionView? {
        collectionViews(in: view).max { $0.bounds.width < $1.bounds.width }
    }

    /// For each list of the iPad root (Catégories, Favoris, Messages), the colours beside and inside its last row: the column
    /// 4 pt left of the row, and the row itself 3 pt above its bottom. An inset-grouped list puts its rows in a block on the
    /// grouped background, so the two differ; a plain list's rows span the column, so they are the same.
    private func lastRowColours() async throws -> [RootTab: (beside: [UInt8], inside: [UInt8])] {
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let model = rootModel()
        let host = UIHostingController(rootView: RootSidebarView(
            model: model, environment: AppEnvironment.make(session: HFRSession(), accountName: nil)
        )
        .environment(makeModel(store: InMemoryCredentialStore())))
        host.overrideUserInterfaceStyle = .light
        host.traitOverrides.horizontalSizeClass = .regular
        host.traitOverrides.verticalSizeClass = .regular
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 1376, height: 1032)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        var found: [RootTab: (beside: [UInt8], inside: [UInt8])] = [:]
        var previous: UICollectionView?
        for tab in [RootTab.categories, .favorites, .messages] {
            model.selectedDestination = .tab(tab)
            // Polls until this tab's list (not the previous one's) shows its title and a row (a cold simulator can take a while).
            var shown: UICollectionView?
            await until(every: .milliseconds(50)) {
                window.layoutIfNeeded()
                guard let list = contentList(in: window), list !== previous, list.visibleCells.count >= 2 else { return false }
                shown = list
                return true
            }
            try await Task.sleep(for: .milliseconds(300))
            window.layoutIfNeeded()
            let list = try #require(shown, "no list with rows in \(tab)")
            previous = list
            let last = try #require(list.visibleCells.max { $0.frame.maxY < $1.frame.maxY }, "no row in \(tab)")
            let frame = last.convert(last.bounds, to: nil)
            found[tab] = (
                colour(of: window, at: CGPoint(x: frame.minX - 4, y: frame.midY)),
                colour(of: window, at: CGPoint(x: frame.midX, y: frame.maxY - 3))
            )
        }
        return found
    }

    @Test func favorisShowsTheBlockOfCategoriesAndMessages() async throws {
        let found = try await lastRowColours()
        let categories = try #require(found[.categories])
        #expect(categories.beside.count == 3 && categories.beside != categories.inside, "Catégories \(categories)")
        for tab in [RootTab.favorites, .messages] {
            let colours = try #require(found[tab])
            #expect(colours.beside == categories.beside, "\(tab) \(colours), Catégories \(categories)")
            #expect(colours.beside != colours.inside, "\(tab): no block, the row spans the column \(colours)")
        }
    }

    /// #1627: the sidebar's section groups are the rounded cards of every other list, and the selected row's tint follows the
    /// card at its first, middle and last row. The Forum section is Catégories, Favoris, Messages (rows 0 to 2 of the list).
    @Test(arguments: [(RootTab.categories, 0), (.favorites, 1), (.messages, 2)])
    func sidebarSectionIsARoundedCardWithItsSelection(tab: RootTab, row: Int) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let model = rootModel()
        let host = UIHostingController(rootView: RootSidebarView(
            model: model, environment: AppEnvironment.make(session: HFRSession(), accountName: nil)
        )
        .environment(makeModel(store: InMemoryCredentialStore())))
        host.overrideUserInterfaceStyle = .light
        host.traitOverrides.horizontalSizeClass = .regular
        host.traitOverrides.verticalSizeClass = .regular
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 1376, height: 1032)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        model.selectedDestination = .tab(tab)
        // Polled on every try with a layout pass (the selection reaches the sidebar a frame later), then again after 20 more
        // passes: the highlight has to survive them (#1572).
        var now = sidebarSample(in: window, row: row)
        await until(every: .milliseconds(50)) {
            now = sidebarSample(in: window, row: row)
            return now.tinted.count == 3 && now.tinted != now.inside
        }
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(20))
            window.layoutIfNeeded()
        }
        now = sidebarSample(in: window, row: row)
        try #require(now.frames.count == 3, "no sidebar rows: \(describeLists(in: window))")
        let selected = now.frames[row]
        // The column beside the card is read inside the sidebar, not off its edge.
        #expect(selected.minX - 4 >= now.list.minX, "the card starts at the list's edge: \(selected), \(now.list)")
        let (beside, inside, tinted) = (now.beside, now.inside, now.tinted)
        // A block: the row differs from the column beside it (the system sidebar style has no card).
        #expect(beside.count == 3 && beside != inside, "no card: beside \(beside), inside \(inside)")
        // The selection is a tint on the row.
        #expect(tinted != inside, "row \(row) not highlighted: selected \(tinted), other \(inside)")
        // Rounded: the section's outer corners show the column, tint included, never a square corner.
        if row == 0 {
            let corner = colour(of: window, at: CGPoint(x: selected.minX + 1, y: selected.minY + 1))
            #expect(corner == beside, "square top corner: \(corner), column \(beside)")
        }
        if row == 2 {
            let corner = colour(of: window, at: CGPoint(x: selected.minX + 1, y: selected.maxY - 2))
            #expect(corner == beside, "square bottom corner: \(corner), column \(beside)")
        }
    }

    /// #1107: the dense look draws its rows on a clear background, which would hide the list's own selection in an iPad
    /// column; the selected topic keeps a highlight there.
    @Test func denseLookKeepsTheSelectedTopicHighlighted() async throws {
        let model = rootModel(favorites: [topicSummary(1), topicSummary(2)])
        let window = try denseRoot(model)
        defer { window.isHidden = true }
        model.selectedDestination = .tab(.favorites)
        await until(every: .milliseconds(50)) {
            window.layoutIfNeeded()
            return (contentList(in: window)?.visibleCells.count ?? 0) >= 3
        }
        model.favorites.selectedTopic = topicSummary(1)
        await expectSelectedRowHighlighted(in: window)
    }

    /// #1107, #1572: the same in Messages, whose rows are equatable views too (#1510).
    @Test func denseLookKeepsTheSelectedConversationHighlighted() async throws {
        let source = FakePrivateMessages()
        source.handler = { _ in
            PrivateMessageListPage(threads: [messageThread(1), messageThread(2)], navigation: PageNavigation(current: 1, last: 1))
        }
        let model = rootModel(messages: source)
        let window = try denseRoot(model)
        defer { window.isHidden = true }
        model.selectedDestination = .tab(.messages)
        await until(every: .milliseconds(50)) {
            window.layoutIfNeeded()
            return model.messages.loader.value != nil && (contentList(in: window)?.visibleCells.count ?? 0) >= 3
        }
        model.messages.selected = messageThread(1)
        await expectSelectedRowHighlighted(in: window)
    }

    /// The iPad root of `model` in a window, with the dense look on (light appearance).
    private func denseRoot(_ model: RootModel) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let experimentalStore = InMemorySettingsStore()
        experimentalStore.set(true, for: SettingKey.experimentalDenseRows)
        let host = UIHostingController(rootView: RootSidebarView(
            model: model, environment: AppEnvironment.make(session: HFRSession(), accountName: nil)
        )
        .environment(makeModel(store: InMemoryCredentialStore()))
        .environment(ExperimentalSettings(store: experimentalStore)))
        host.overrideUserInterfaceStyle = .light
        host.traitOverrides.horizontalSizeClass = .regular
        host.traitOverrides.verticalSizeClass = .regular
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 1376, height: 1032)
        window.rootViewController = host
        window.isHidden = false
        return window
    }

    /// One sample of the content list's last two cells: the selected row, then the other one, and how many cells there were.
    private struct RowColours {
        var selected: [UInt8] = []
        var other: [UInt8] = []
        var rows = 0
    }

    /// The colours of the content list's last two cells (the selected row, then the other one), sampled after a layout pass.
    private func lastTwoRowColours(in window: UIWindow) -> RowColours {
        window.layoutIfNeeded()
        let cells = contentList(in: window)?.visibleCells.sorted { $0.frame.minY < $1.frame.minY } ?? []
        guard cells.count >= 2 else { return RowColours(rows: cells.count) }
        let selected = cells[cells.count - 2].convert(cells[cells.count - 2].bounds, to: nil)
        let other = cells[cells.count - 1].convert(cells[cells.count - 1].bounds, to: nil)
        return RowColours(
            selected: colour(of: window, at: CGPoint(x: selected.maxX - 3, y: selected.maxY - 3)),
            other: colour(of: window, at: CGPoint(x: other.maxX - 3, y: other.maxY - 3)),
            rows: cells.count
        )
    }

    /// The selected row (the second last) is drawn unlike the other one (the last), and stays so. Polled with a layout pass on
    /// every try, never a fixed wait, then checked again after 20 more passes: the highlight has to survive repeated layout
    /// passes. A fixed 800 ms wait and a single layout hid a highlight that a later pass dropped (#1572, failed twice on CI).
    private func expectSelectedRowHighlighted(in window: UIWindow) async {
        var sample = lastTwoRowColours(in: window)
        await until(every: .milliseconds(50)) {
            sample = lastTwoRowColours(in: window)
            return sample.selected.count == 3 && sample.selected != sample.other
        }
        #expect(sample.selected.count == 3 && sample.selected != sample.other,
                "selected \(sample.selected), other \(sample.other), rows \(sample.rows)")
        for _ in 0..<20 {
            try? await Task.sleep(for: .milliseconds(20))
            window.layoutIfNeeded()
        }
        let later = lastTwoRowColours(in: window)
        #expect(later.selected.count == 3 && later.selected != later.other,
                "after 20 layout passes: selected \(later.selected), other \(later.other), rows \(later.rows)")
    }
}

/// The sidebar's list and its sampling (#1627), apart from the suite's body.
extension RegularWidthListStyleTests {
    /// Items per section of the sidebar's list: Forum (3), Outils (2), Plus (5), plus one each if the list counts a header as an item.
    private static let sidebarSections = [3, 2, 5]

    /// The sidebar's list, found by its shape (three sections of 3, 2 and 5 rows), not by its place: the columns beside it are lists too.
    private func sidebarList(in view: UIView) -> UICollectionView? {
        collectionViews(in: view).first { list in
            let counts = (0..<list.numberOfSections).map { list.numberOfItems(inSection: $0) }
            return counts == Self.sidebarSections || counts == Self.sidebarSections.map { $0 + 1 }
        }
    }

    /// The split view controller of the root, whatever the idiom: on the phone-idiom simulator UIKit keeps the sidebar hidden
    /// (overlay) until it is shown, and a hidden column has no list at all (CI of 164a18c5: one list, the content's).
    private func splitController(in controller: UIViewController?) -> UISplitViewController? {
        guard let controller else { return nil }
        if let split = controller as? UISplitViewController { return split }
        return (controller.children + [controller.presentedViewController].compactMap { $0 }).lazy
            .compactMap { splitController(in: $0) }.first
    }

    /// What every collection view of `window` holds, and the split's state, for a failure message.
    private func describeLists(in window: UIWindow) -> String {
        let split = splitController(in: window.rootViewController)
        let mode = split.map { "mode \($0.displayMode.rawValue), collapsed \($0.isCollapsed)" } ?? "none"
        let state = "split \(mode): "
        return state + collectionViews(in: window).map { list in
            let counts = (0..<list.numberOfSections).map { list.numberOfItems(inSection: $0) }
            return "\(counts)@\(Int(list.convert(list.bounds, to: nil).minX)) visible \(list.visibleCells.count)"
        }.joined(separator: "; ")
    }

    /// The sidebar's rows, the card's frame and the colours sampled after a layout pass (#1627).
    private struct SidebarSample {
        var frames: [CGRect] = []
        var list = CGRect.zero
        var beside: [UInt8] = []
        var inside: [UInt8] = []
        var tinted: [UInt8] = []
    }

    /// One sample of the sidebar with `row` (0 to 2, the Forum section) selected: the column beside its card, another row of the
    /// card, and the selected row's right side. `frames` holds the three rows of the Forum section, empty until all are laid out.
    private func sidebarSample(in window: UIWindow, row: Int) -> SidebarSample {
        window.layoutIfNeeded()
        guard let list = sidebarList(in: window) else {
            splitController(in: window.rootViewController)?.show(.primary)
            return SidebarSample()
        }
        // A header counted as an item shifts the rows by one.
        let first = list.numberOfItems(inSection: 0) - Self.sidebarSections[0]
        let frames = (0..<3).compactMap { list.cellForItem(at: IndexPath(item: first + $0, section: 0)) }
            .map { $0.convert($0.bounds, to: nil) }
        guard frames.count == 3 else { return SidebarSample() }
        let selected = frames[row], other = frames[(row + 1) % 3]
        return SidebarSample(
            frames: frames, list: list.convert(list.bounds, to: nil),
            beside: colour(of: window, at: CGPoint(x: selected.minX - 4, y: selected.midY)),
            inside: colour(of: window, at: CGPoint(x: other.minX + other.width * 0.9, y: other.midY)),
            tinted: colour(of: window, at: CGPoint(x: selected.minX + selected.width * 0.9, y: selected.midY))
        )
    }
}
