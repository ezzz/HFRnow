import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// #2031: the sheets with typed text and the writes that are not a composer's hold a filter's batch too.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct HeldBatchSheetTests {
    /// The reader's alert, AQ and bookmark, as `TopicReaderView` installs them, their answers told on the reader.
    private struct Actions {
        let alerts: ModeratorAlertModel
        let form: ScriptedAlertForm
        let bookmarks: BookmarkActionModel
        let quality: AQRig
    }

    private func install(on reader: TopicReaderModel) throws -> Actions {
        let form = ScriptedAlertForm(.success("Votre alerte a été envoyée"), holds: true)
        let actions = Actions(
            alerts: ModeratorAlertModel(
                alerter: ScriptedAlerter(.success(.form(form.prepared))), mailAddress: nil,
                confirm: { [weak reader] in reader?.showMenuFeedback($0) }, openMail: { _ in }
            ),
            form: form, bookmarks: BookmarkActionModel(mpStorage: nil, confirm: { _ in }),
            quality: try QualityAlertAQTestSupport.rig(alerts: nil, create: nil)
        )
        reader.watchWrites(alerts: actions.alerts, bookmarks: actions.bookmarks, qualityAlerts: actions.quality.model)
        return actions
    }

    /// The reason typed, then the alert being sent, both keep the reader; HFR's sentence is said over the filtered posts.
    @Test func theModeratorAlertHoldsTheBatchUntilItsAnswer() async throws {
        let column = try await HeldBatchColumn.make()
        let actions = try install(on: column.reader)
        await actions.alerts.start(alertContext())
        let sheet = try #require(actions.alerts.composer)
        sheet.reason = "Insulte"
        await column.finishRun()
        #expect(await column.isHeld())
        let sending = Task { await sheet.send() }
        #expect(await eventually { await actions.form.isHolding })
        #expect(await column.isHeld())
        #expect(sheet.reason == "Insulte")
        await actions.form.release()
        await sending.value
        #expect(await column.opened())
        #expect(column.model.readerSlot.model?.menuFeedback == "Votre alerte a été envoyée")
        #expect(await actions.form.reasons == ["Insulte"])
    }

    /// The sheet swiped away during the send: the send goes on, and the batch still waits for HFR's sentence.
    @Test func anAlertSwipedAwayDuringItsSendHoldsTheBatch() async throws {
        let column = try await HeldBatchColumn.make()
        let actions = try install(on: column.reader)
        await actions.alerts.start(alertContext())
        let sheet = try #require(actions.alerts.composer)
        sheet.reason = "Insulte"
        let sending = Task { await sheet.send() }
        #expect(await eventually { await actions.form.isHolding })
        actions.alerts.composer = nil // the swipe-down
        await column.finishRun()
        #expect(await column.isHeld())
        #expect(!actions.alerts.isIdle)
        await actions.form.release()
        await sending.value
        #expect(actions.alerts.isIdle)
        #expect(await column.opened())
        #expect(column.model.readerSlot.model?.menuFeedback == "Votre alerte a été envoyée")
    }

    /// An alert that may have left says so in an alert of its own, which the member reads first.
    @Test func theAlertsFailureIsReadBeforeTheBatchOpens() async throws {
        let column = try await HeldBatchColumn.make()
        let actions = try install(on: column.reader)
        actions.alerts.failure = ModeratorAlertModel.Failure(title: "Alerte non confirmée", message: "Vérifiez.")
        await column.finishRun()
        #expect(await column.isHeld())
        actions.alerts.failure = nil
        #expect(await column.opened())
    }

    @Test func theTitleOfAnAlerteQualitayHoldsTheBatch() async throws {
        let column = try await HeldBatchColumn.make()
        let actions = try install(on: column.reader)
        actions.quality.model.prompt = QualityAlertAQTestSupport.draft()
        await column.finishRun()
        #expect(await column.isHeld())
        actions.quality.model.prompt = nil
        #expect(await column.opened())
    }

    @Test func theTitleOfABookmarkHoldsTheBatch() async throws {
        let column = try await HeldBatchColumn.make()
        let actions = try install(on: column.reader)
        actions.bookmarks.prompt = BookmarkActionModel.Draft(BookmarkActionModelTests.context())
        await column.finishRun()
        #expect(await column.isHeld())
        actions.bookmarks.prompt = nil
        #expect(await column.opened())
    }

    /// The search, the page number, the login, a smiley, an image, the in-app browser; the poll; the share sheet.
    @Test(arguments: [ReaderCover.sheet, .poll, .share])
    func aSheetOverTheReaderHoldsTheBatch(cover: ReaderCover) async throws {
        let column = try await HeldBatchColumn.make()
        column.reader.cover(cover, isOpen: true)
        await column.finishRun()
        #expect(await column.isHeld())
        column.reader.cover(cover, isOpen: false)
        #expect(await column.opened())
    }

    /// « Favoris », the check of an AQ, the read of an alert form: the action of a menu still has an answer to give.
    @Test func anActionOfAMessageMenuHoldsTheBatch() async throws {
        let column = try await HeldBatchColumn.make()
        column.reader.actionsUnderWay = 1
        await column.finishRun()
        #expect(await column.isHeld())
        column.reader.showMenuFeedback("Favori ajouté")
        column.reader.actionsUnderWay = 0
        #expect(await column.opened())
        #expect(column.model.readerSlot.model?.menuFeedback == "Favori ajouté")
    }

    /// The menu's own path counts the action, from the tap to its answer.
    @Test func aPickedEntryIsUnderWayUntilItEnds() async throws {
        let reader = TopicReaderModel(
            target: ReaderTarget(source: .topic(readerTopic)), title: "Sujet", source: FakeTopicPages { _ in quotablePage() }
        )
        var wasUnderWay = false
        reader.install(MessageActionRegistry([
            QuoteActionHandler(canQuote: { _ in true }, quote: { [weak reader] _ in wasUnderWay = reader?.holdsColumn ?? false })
        ]))
        await reader.onAppear()
        reader.requestMenu(post: 100, source: .message, token: try #require(reader.document?.token))
        await reader.perform(.quote, in: try #require(reader.presentedMenu))
        #expect(wasUnderWay && !reader.holdsColumn)
    }

    /// The profile of the author menu leads to its private message.
    @Test func theAuthorsProfileHoldsTheBatch() async throws {
        let column = try await HeldBatchColumn.make()
        let flow = AuthorMenuFlow()
        let makeProfile: @MainActor (Int) -> UserProfileModel = { UserProfileModel(memberID: $0, source: FakeUserProfiles([])) }
        _ = flow.handlers(reader: column.reader, composer: nil, makeProfile: makeProfile, confirm: { _ in })
        flow.show(makeProfile(1234))
        await column.finishRun()
        #expect(await column.isHeld())
        flow.profile = nil
        #expect(await column.opened())
    }
}

/// #2031: a vote that may have reached HFR leaves its topic to check, as an unconfirmed reply does.
@MainActor
struct UnconfirmedVoteTests {
    private struct Voter: PollVoting {
        let error: PollVoteError
        func vote(_ choices: Set<Int>, in poll: Poll) async throws(PollVoteError) -> PollVoteResult { throw error }
        func viewResults(of poll: Poll) async throws(PollVoteError) -> PollVoteResult { throw error }
    }

    @Test func onlyAnUnconfirmedVoteIsLeftToCheck() async throws {
        for (error, isLeftToCheck) in [(PollVoteError.unconfirmed(.transport(.timedOut)), true), (.alreadyVoted, false)] {
            var page = quotablePage()
            page.poll = Poll(
                question: "Q ?",
                kind: .votable(options: [PollOption(id: 1, text: "Oui", fieldName: "reponse")], hiddenFields: ["cat": "13"])
            )
            let shown = page
            let reader = TopicReaderModel(
                target: ReaderTarget(source: .topic(readerTopic)), title: "Sujet", source: FakeTopicPages { _ in shown }
            )
            await reader.onAppear()
            let poll = try #require(reader.pollModel(voter: Voter(error: error), account: "user1"))
            poll.toggle(1)
            await poll.vote()
            #expect((reader.writeOutcome == .toCheck) == isLeftToCheck)
            #expect(reader.holdsColumn == isLeftToCheck)
        }
    }
}
