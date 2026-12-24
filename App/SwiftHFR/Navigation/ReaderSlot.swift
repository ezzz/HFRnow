import HFRModels
import Observation

/// The reader of "the selected row", written once for every list that opens its rows in a reader: topics (`NavigationModel`),
/// Messages, search and À propos (#1537). It owns which reader is open, when it is rebuilt and when the readers its links
/// pushed are closed, so a fix such as #512 / #1089 / #1533 reaches every list together.
///
/// The slot builds a reader only for an id it was asked for: the default opening of a row stays with the caller (a flag or a row
/// link for topics, the latest message for Messages, the matching message for search), passed to `reader(id:title:default:)`.
@MainActor
@Observable
final class ReaderSlot<ID: Hashable> {
    /// Bumped by every `open(id:at:)`, so the host's view is rebuilt (`.id(...)`) even when the row stays selected.
    private(set) var generation = 0

    @ObservationIgnored private let topicPages: any TopicPageSource
    @ObservationIgnored private let renderOptions: @Sendable () -> ReaderRenderOptions
    /// Created once per selection so a view update never refetches the page (E25).
    @ObservationIgnored private var current: (id: ID, model: TopicReaderModel)?
    /// The page a row menu asked for, used by the next reader of that id instead of the row's default opening.
    @ObservationIgnored private var requested: (id: ID, opening: TopicOpening)?

    /// A slot whose readers load through `topicPages` and render with `renderOptions`.
    init(
        topicPages: any TopicPageSource,
        renderOptions: @escaping @Sendable () -> ReaderRenderOptions = { ReaderRenderOptions() }
    ) {
        self.topicPages = topicPages
        self.renderOptions = renderOptions
    }

    /// The reader on screen, nil when none was built or it was dropped.
    var model: TopicReaderModel? { current?.model }

    /// The column id of the host's view: one per reader, so a new reader replaces the root of the column's stack
    /// (`ReaderColumnStack`), and the drop of the old one pops what its links pushed.
    func columnID(for id: ID) -> String { "\(id)#\(generation)" }

    /// The reader of `id`: the same model while `id` stays selected, a new one (a new load) for another id, opened at the row
    /// menu's page if `open(id:at:)` asked for one, else at `default()`. Nil when neither names a page.
    func reader(id: ID, title: String, default makeOpening: () -> TopicOpening?) -> TopicReaderModel? {
        if let current, current.id == id { return current.model }
        // The selection already dropped it (`selectionChanged(to:)`); kept for a caller that asks for another id directly.
        drop()
        let opening = requested?.id == id ? requested?.opening : makeOpening()
        requested = nil
        guard let opening else { return nil }
        let model = TopicReaderModel(
            target: opening.target, title: title, source: topicPages, opensAtLastMessage: opening.atLastMessage,
            renderOptions: renderOptions
        )
        current = (id, model)
        return model
    }

    /// Whether `reader(id:title:default:)` would give a reader for `id`: one is on screen, a row menu asked for a page, or the
    /// default names one. Builds nothing, so a model's layout rule can ask it (#1872: the split's detail « has content »).
    func hasReader(id: ID, default makeOpening: () -> TopicOpening?) -> Bool {
        current?.id == id || requested?.id == id || makeOpening() != nil
    }

    /// Opens `id` at `opening` (a row menu's "Première page", "Dernière page"…): a new reader, even for the id on screen. The
    /// caller then selects the row. The drop pops a link's reader off the column's stack, which stays (`ReaderColumnStack`,
    /// #2017): without it, the new reader opens under it (#1089).
    func open(id: ID, at opening: TopicOpening) {
        requested = (id, opening)
        drop()
        generation += 1
    }

    /// Opens `id` in the filter mode of `filter` (#2031), over whatever it showed: a new reader, as `open(id:at:)`. The caller then
    /// selects the row, which keeps it (`selectionChanged(to:)`).
    func open(id: ID, title: String, filter: ReaderPostFilter) {
        requested = nil
        drop()
        generation += 1
        let target = ReaderTarget(source: .topic(filter.result.topic), page: filter.result.endPage)
        current = (id, TopicReaderModel(target: target, title: title, source: topicPages, renderOptions: renderOptions, postFilter: filter))
    }

    /// Whether the reader of `id` on screen is in the filter mode (#2031).
    func showsFilter(id: ID) -> Bool { current?.id == id && current?.model.postFilter != nil }

    /// Stops what the filter mode of the reader on screen is reading: the session goes away.
    func cancelFilter() { current?.model.postFilter?.cancel() }

    /// The selection moved to `id` (nil: none). Another id, or none, drops the reader with what its links pushed: the detail
    /// column keeps its stack and only replaces its root (`ReaderColumnStack`), so what a link pushed must be popped, and a covered
    /// reader's view skips its leave and stop path (`TopicReaderView` `onDisappear`), so the closing lets it run (#512, #1089, #1533).
    func selectionChanged(to id: ID?) {
        if id != current?.id { drop() }
    }

    /// Closes the readers the current reader's links opened, keeping that reader and its page: a fold or an unfold of the
    /// iPhone Duo carries the root reader only (`RootModel.rootSwapped`).
    func closeLinkedReaders() {
        current?.model.closeLinkedReaders()
    }

    /// Forgets the reader and any pending row-menu opening (another source starts from nothing).
    func reset() {
        drop()
        requested = nil
    }

    private func drop() {
        current?.model.closeLinkedReaders()
        cancelFilter()
        current = nil
    }
}
