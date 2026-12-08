import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// #1554: `RootModel` wires the root's reader filter to the lists' models, so a run started from a Catégories or Favoris row
/// hides the entry of every other reader (two result sheets cannot present at once).
@MainActor @Suite(.timeLimit(.minutes(5)))
struct ReaderFilterSiblingsTests {
    @Test func aRunOfEitherListOccupiesTheRootsReaderFilter() async {
        let gate = AsyncGate()
        let source = FakeFilteredSource { page, _, _ in await gate.wait(); return filteredBatch(start: page, end: page) }
        let services = FilteredPostsServices(source: source, criteria: { FilteredPostsCriteria() }, normalizer: LiveContentNormalizer())
        let data = FakeDataSource()
        let forums = ForumListModel(dataSource: data)
        let root = RootModel(
            forums: forums,
            categories: NavigationModel(dataSource: data, forums: forums, filteredPosts: services),
            favorites: NavigationModel(dataSource: data, forums: forums, filteredPosts: services),
            messages: MessageListModel(source: FakePrivateMessages()),
            store: InMemorySettingsStore()
        )
        #expect(!root.readerFiltering.isOccupied)
        root.categories.filtering.start(topic: filterTopic, title: "Sujet", page: 1, after: nil)
        #expect(root.readerFiltering.isOccupied, "Catégories' run")
        await gate.open()
        await root.categories.filtering.settle()
        root.categories.filtering.closeResult()
        #expect(!root.readerFiltering.isOccupied)
        root.favorites.filtering.start(topic: filterTopic, title: "Sujet", page: 1, after: nil)
        #expect(root.readerFiltering.isOccupied, "Favoris' run")
        await root.favorites.filtering.settle()
    }
}
