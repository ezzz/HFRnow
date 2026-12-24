import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// The row actions of the lists (LOT-125): "Lu" stays until the next load, "Supprimer" acts only on HFR's confirmation.
@MainActor
struct TopicRowActionsTests {
    func favoritesList(
        _ topics: [TopicSummary], writer: FakeFlagWriter? = FakeFlagWriter(), source: TopicSource = .flagged
    ) async -> (TopicListModel, FakeDataSource) {
        let data = FakeDataSource()
        data.favoritesHandler = { _ in FavoritesPage(sections: [favoriteSection(13, topics)]) }
        let model = TopicListModel(
            source: source, dataSource: data, isLoggedIn: { true },
            flagActions: writer.map { TopicFlagActions(writer: $0) }
        )
        await model.loadIfNeeded()
        return (model, data)
    }

    func forumList(
        _ topics: [TopicSummary], writer: FakeFlagWriter = FakeFlagWriter()
    ) async -> (TopicListModel, FakeDataSource) {
        let data = FakeDataSource()
        data.topicHandler = { _, _ in TopicListPage(topics: topics, navigation: PageNavigation(current: 1, last: 1)) }
        let model = TopicListModel(
            source: .forum(.forum(13), title: "Discussions"), dataSource: data, isLoggedIn: { true },
            flagActions: TopicFlagActions(writer: writer)
        )
        await model.loadIfNeeded()
        return (model, data)
    }

    func titles(_ model: TopicListModel) -> [String] { model.displayedGroups.flatMap(\.topics).map(\.title) }

    @Test func luShowsAnUnreadForumRowReadSendsNothingAndLastsUntilTheNextLoad() async {
        let writer = FakeFlagWriter()
        let topic = flaggedTopic(1, read: .unread)
        let (model, _) = await forumList([topic], writer: writer)
        #expect(!model.isRead(topic))
        #expect(model.markRead(topic) == nil, "a forum list's « Lu » is local, as legacy")
        #expect(model.isRead(topic) && model.isMarkedRead(topic))
        #expect(writer.removed.isEmpty && writer.added.isEmpty && writer.readPages.isEmpty)
        await model.refresh()
        #expect(!model.isRead(topic))
    }

    @Test func aFailedLoadKeepsTheLocalMarks() async {
        let topic = flaggedTopic(1, read: .unread)
        let (model, data) = await forumList([topic])
        model.markRead(topic)
        data.topicHandler = { (_, _) async throws(ListLoadError) -> TopicListPage in throw .offline }
        await model.refresh()
        #expect(model.isRead(topic))
    }

    @Test func aForumRowWithoutFlagOffersNeitherSwipe() async {
        let plain = flaggedTopic(1, flag: nil, read: .unread)
        let flagged = flaggedTopic(2, read: .unread)
        var linkOnly = flaggedTopic(3, flag: nil, read: .unread)
        linkOnly.flagPath = "/forum2.php?config=hfr.inc&cat=13&post=3&page=1#t9"
        let (model, _) = await forumList([plain, flagged, linkOnly])
        #expect(!model.canMarkRead(plain) && !model.canRemoveFlag(plain))
        model.markRead(plain)
        #expect(!model.isRead(plain))
        #expect(model.canMarkRead(flagged) && model.canRemoveFlag(flagged))
        // Legacy `topicHasFlag` also accepts a flag link alone (an unknown flag image).
        #expect(model.canMarkRead(linkOnly) && model.canRemoveFlag(linkOnly))
    }

    /// A reload that left before the removal brings HFR's page from before it: the row must not come back flagged.
    @Test func aLoadThatStartedBeforeARemovalKeepsIt() async {
        let topic = flaggedTopic(1)
        let (model, data) = await favoritesList([topic])
        let gate = AsyncGate()
        data.favoritesHandler = { _ in
            await gate.wait()
            return FavoritesPage(sections: [favoriteSection(13, [topic])])
        }
        let reload = Task { await model.refresh() }
        while !model.loader.isLoading { await Task.yield() }
        await model.removeFlag(topic)
        await gate.open()
        await reload.value
        #expect(titles(model).isEmpty)
        #expect(!model.canRemoveFlag(topic))
        await model.refresh()
        #expect(titles(model) == ["Sujet 1"])
    }

    @Test func aLoadThatStartedBeforeALuKeepsIt() async {
        let topic = flaggedTopic(1, read: .unread)
        let (model, data) = await forumList([topic])
        let gate = AsyncGate()
        data.topicHandler = { _, _ in
            await gate.wait()
            return TopicListPage(topics: [topic], navigation: PageNavigation(current: 1, last: 1))
        }
        let reload = Task { await model.refresh() }
        while !model.loader.isLoading { await Task.yield() }
        model.markRead(topic)
        await gate.open()
        await reload.value
        #expect(model.isMarkedRead(topic))
    }

    /// CodeRabbit on #542: refresh A starts after the mark, refresh B supersedes it; A returns (its page dropped) before B
    /// fails. Only the page a load put on screen may drop marks, so the mark survives both.
    @Test func aSupersededLoadNeverDropsAMark() async {
        let topic = flaggedTopic(1, read: .unread)
        let (model, data) = await forumList([topic])
        model.markRead(topic)
        let calls = CallCounter()
        let first = AsyncGate()
        let second = AsyncGate()
        data.topicHandler = { (_, _) async throws(ListLoadError) -> TopicListPage in
            if await calls.next() == 1 {
                await first.wait()
                return TopicListPage(topics: [topic], navigation: PageNavigation(current: 1, last: 1))
            }
            await second.wait()
            throw .offline
        }
        let refreshA = Task { await model.refresh() }
        while await calls.count < 1 { await Task.yield() }
        let refreshB = Task { await model.refresh() }
        while await calls.count < 2 { await Task.yield() }
        await first.open()
        await refreshA.value
        #expect(model.isMarkedRead(topic))
        await second.open()
        await refreshB.value
        #expect(model.loader.error == .offline)
        #expect(model.isMarkedRead(topic))
    }

    @Test func supprimerIsHiddenLoggedOutAndWithoutATopicNumber() async {
        let topic = flaggedTopic(1)
        let (loggedOut, _) = await favoritesList([topic], writer: nil)
        #expect(!loggedOut.canRemoveFlag(topic))
        var anonymous = flaggedTopic(2)
        anonymous.topicID = nil
        let (model, _) = await favoritesList([anonymous])
        #expect(!model.canRemoveFlag(anonymous))
    }

    @Test func aConfirmedRemovalTakesTheRowOutOfTheFavouritesList() async {
        let writer = FakeFlagWriter()
        let kept = flaggedTopic(1)
        let removed = flaggedTopic(2)
        let (model, _) = await favoritesList([kept, removed], writer: writer)
        await model.removeFlag(removed)
        #expect(writer.removed == [TopicID(category: .forum(13), topic: 2)])
        #expect(titles(model) == ["Sujet 1"])
        #expect(model.actionFailure == nil)
        #expect(!model.isRemovingFlag(removed))
    }

    @Test func aConfirmedRemovalKeepsAForumRowWithoutItsFlag() async {
        let topic = flaggedTopic(3, read: .unread)
        let (model, _) = await forumList([topic])
        await model.removeFlag(topic)
        #expect(titles(model) == ["Sujet 3"])
        #expect(!model.hasFlag(topic))
        #expect(!model.canRemoveFlag(topic) && !model.canMarkRead(topic))
    }

    @Test(arguments: [
        TopicFlagError.unconfirmed(.unrecognizedAnswer(message: nil)),
        TopicFlagError.network(.offline),
        TopicFlagError.rejected(message: "Refusé"),
        TopicFlagError.sessionNotConfirmed(.expired(.noIdentityCookie)),
        TopicFlagError.missingToken,
        TopicFlagError.notLoggedIn
    ])
    func aFailureRestoresTheRowAndSaysWhyInFrench(error: TopicFlagError) async {
        let writer = FakeFlagWriter()
        writer.removeHandler = { (_) async throws(TopicFlagError) -> TopicFlagResult in throw error }
        let topic = flaggedTopic(1)
        let (model, _) = await favoritesList([topic], writer: writer)
        await model.removeFlag(topic)
        #expect(titles(model) == ["Sujet 1"])
        #expect(model.hasFlag(topic))
        #expect(model.actionFailure == TopicFlagActions.reason(for: error))
        #expect(writer.removed.count == 1)
        model.clearActionFailure()
        #expect(model.actionFailure == nil)
    }

    @Test func anUnconfirmedRemovalIsNeverResentOnItsOwn() async {
        let writer = FakeFlagWriter()
        writer.removeHandler = { (_) async throws(TopicFlagError) -> TopicFlagResult in
            throw .unconfirmed(.transport(.timedOut))
        }
        let topic = flaggedTopic(1)
        let (model, _) = await favoritesList([topic], writer: writer)
        await model.removeFlag(topic)
        #expect(writer.removed.count == 1)
        #expect(model.actionFailure?.contains("Actualisez pour vérifier") == true)
    }

    /// Issue #564: `removeFlag` marks the row on the main actor, then the request reaches the writer from another executor;
    /// on a loaded CI runner the second tap and the count ran in between (0 sent). The test waits for the request at the
    /// writer, so the second tap meets a removal that is really in flight.
    @Test(.timeLimit(.minutes(1))) func aRemovalInFlightIsNotSentTwice() async {
        let writer = FakeFlagWriter()
        let gate = AsyncGate()
        writer.removeHandler = { topic in
            await gate.wait()
            return confirmed(.removeFavoriteFromList, topic, "Drapeaux effacés avec succès")
        }
        let topic = flaggedTopic(1)
        let (model, _) = await favoritesList([topic], writer: writer)
        let first = Task { await model.removeFlag(topic) }
        while writer.removed.isEmpty { await Task.yield() }
        #expect(model.isRemovingFlag(topic))
        await model.removeFlag(topic)
        #expect(writer.removed.count == 1)
        await gate.open()
        await first.value
        #expect(!model.isRemovingFlag(topic))
        #expect(titles(model).isEmpty)
    }

    /// #1162: the context menu hides "Supprimer" while the removal runs (the swipe button keeps its disabled state) and shows it
    /// again after; "Filtrer les posts" stays offered on the flags list and is hidden only while a filter run is busy.
    @Test(.timeLimit(.minutes(1))) func theContextMenuHidesWhatCannotRunInsteadOfDimmingIt() async {
        let writer = FakeFlagWriter()
        let gate = AsyncGate()
        writer.removeHandler = { topic in
            await gate.wait()
            return confirmed(.removeFavoriteFromList, topic, "Drapeaux effacés avec succès")
        }
        let topic = flaggedTopic(1)
        let (model, _) = await favoritesList([topic], writer: writer)
        #expect(model.menuOffersRemove(topic))
        let removal = Task { await model.removeFlag(topic) }
        while writer.removed.isEmpty { await Task.yield() }
        #expect(model.canRemoveFlag(topic), "the swipe button is still built, dimmed")
        #expect(!model.menuOffersRemove(topic), "the menu entry is gone while it runs")
        await gate.open()
        await removal.value
        #expect(model.menuOffersFilter(flaggedTopic(2), filterIsBusy: false), "offered on Drapeaux & Favoris too (#1709)")
    }

    /// « Filtrer les posts » is offered on a row of both Favoris modes (legacy `Favorites.swift:412-434` @ 87fe0d1c, whatever
    /// `vos_sujets`, #1709) while no filter run is busy, and left out (not dimmed) while one is; a forum list does not offer it.
    @Test(arguments: [TopicSource.flagged, .favorites])
    func theFilterEntryIsOfferedInBothFavorisModesWhileIdleAndHiddenWhileBusy(source: TopicSource) async {
        let topic = flaggedTopic(2)
        let (favorites, _) = await favoritesList([topic], source: source)
        #expect(favorites.menuOffersFilter(topic, filterIsBusy: false))
        #expect(!favorites.menuOffersFilter(topic, filterIsBusy: true), "no dimmed « Filtrer les posts »")
    }

    @Test func theFilterEntryIsNotOfferedOnAForumList() async {
        let topic = flaggedTopic(2)
        let (forum, _) = await forumList([topic])
        #expect(!forum.menuOffersFilter(topic, filterIsBusy: false), "legacy's forum rows have no filter entry")
    }

    @Test func theNextLoadShowsHFRsStateAgain() async {
        let topic = flaggedTopic(1)
        let (model, _) = await favoritesList([topic])
        await model.removeFlag(topic)
        #expect(titles(model).isEmpty)
        await model.refresh()
        #expect(titles(model) == ["Sujet 1"])
    }
}

/// The failure messages and the retry of a removal (#1056), kept apart so the suite stays under the type body limit.
extension TopicRowActionsTests {

    @Test func everyFailureSaysWhetherAnythingLeft() {
        let notSent: [TopicFlagError] = [
            .invalidLink, .invalidTopic, .sessionNotConfirmed(.expired(.noIdentityCookie)), .sessionChanged, .missingToken,
            .favoriteLinkMissing, .network(.offline)
        ]
        for error in notSent { #expect(TopicFlagActions.reason(for: error).contains("rien n’a été envoyé")) }
        #expect(TopicFlagActions.reason(for: .unconfirmed(.transport(.timedOut))).contains("a pu être faite"))
        #expect(TopicFlagActions.reason(for: .rejected(message: "Non")) == "Le forum a refusé : Non")
        #expect(TopicFlagActions.reason(for: .rejected(message: nil)) == "Le forum a refusé l’action.")
    }

    /// #1056, #1951: « Ajoutez de nouveau votre compte » only when HFR proved the session logged out; an unconfirmed check says
    /// which check failed and offers to try again. Every case says nothing left.
    @Test func theSessionMessagesTellAnExpiredSessionFromAnUnconfirmedCheck() {
        let expired: [SessionHealth] = [.expired(.noIdentityCookie), .expired(.credentialsRefused)]
        let unconfirmed: [SessionHealth] = [
            .unconfirmed(.unrecognizedPage), .unconfirmed(.identityNotConfirmed), .unconfirmed(.sessionChanged)
        ]
        for health in expired + unconfirmed {
            #expect(TopicFlagActions.session(health).contains("rien n’a été envoyé"), "\(health)")
        }
        for health in expired { #expect(TopicFlagActions.session(health).contains("Ajoutez de nouveau votre compte"), "\(health)") }
        for health in unconfirmed {
            #expect(!TopicFlagActions.session(health).contains("Ajoutez de nouveau"), "\(health)")
            #expect(TopicFlagActions.session(health).contains("Réessayez"), "\(health)")
        }
        // Each case reads differently, so a screenshot from a device names the check that failed.
        #expect(Set((expired + unconfirmed).map(TopicFlagActions.session)).count == expired.count + unconfirmed.count)
    }

    /// #1056: a removal refused by an unconfirmed session check (nothing sent) offers « Réessayer », and the retry sends it.
    @Test func anUnconfirmedSessionCheckOffersARetryThatSendsAgain() async {
        let writer = FakeFlagWriter()
        let attempts = AttemptCounter()
        writer.removeHandler = { (topic) async throws(TopicFlagError) -> TopicFlagResult in
            if await attempts.next() == 1 { throw .sessionNotConfirmed(.unconfirmed(.identityNotConfirmed)) }
            return confirmed(.removeFavoriteFromList, topic, "Drapeaux effacés avec succès")
        }
        let topic = flaggedTopic(1)
        let (model, _) = await favoritesList([topic], writer: writer)
        await model.removeFlag(topic)
        #expect(model.retryableRemoval == topic)
        #expect(model.actionFailure == TopicFlagActions.session(.unconfirmed(.identityNotConfirmed)))
        await model.removeFlag(topic)
        #expect(titles(model).isEmpty)
        #expect(writer.removed.count == 2)
        model.clearActionFailure()
        #expect(model.retryableRemoval == nil)
    }

    /// #1200 P2: a login landing between the check and the write sent nothing, and may not land again: « Réessayer ».
    @Test func aSessionThatChangedDuringTheCheckOffersARetry() async {
        let writer = FakeFlagWriter()
        writer.removeHandler = { (_) async throws(TopicFlagError) -> TopicFlagResult in throw .sessionChanged }
        let topic = flaggedTopic(1)
        let (model, _) = await favoritesList([topic], writer: writer)
        await model.removeFlag(topic)
        #expect(model.retryableRemoval == topic)
        #expect(model.actionFailure == TopicFlagActions.session(.unconfirmed(.sessionChanged)))
    }

    /// A write that may have left, an expired session or HFR's refusal is never offered again from the alert (#1056).
    @Test(arguments: [
        TopicFlagError.unconfirmed(.unrecognizedAnswer(message: nil)),
        TopicFlagError.sessionNotConfirmed(.expired(.credentialsRefused)),
        TopicFlagError.rejected(message: "Refusé"),
        TopicFlagError.missingToken
    ])
    func onlyANothingSentFailureThatMayPassOffersARetry(error: TopicFlagError) async {
        let writer = FakeFlagWriter()
        writer.removeHandler = { (_) async throws(TopicFlagError) -> TopicFlagResult in throw error }
        let topic = flaggedTopic(1)
        let (model, _) = await favoritesList([topic], writer: writer)
        await model.removeFlag(topic)
        #expect(model.actionFailure != nil)
        #expect(model.retryableRemoval == nil)
    }
}

/// Holds a scripted answer until the test opens it.
actor AsyncGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

/// Numbers the calls of a scripted handler.
actor CallCounter {
    private(set) var count = 0

    func next() -> Int {
        count += 1
        return count
    }
}

/// Counts a fake's calls across tasks.
actor AttemptCounter {
    private var count = 0

    /// The 1-based number of this call.
    func next() -> Int {
        count += 1
        return count
    }
}
