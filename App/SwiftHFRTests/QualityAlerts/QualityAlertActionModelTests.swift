import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import Testing

/// « AQ » of the message menu (LOT-134) over the real `AQClient` and the captured AQ answers (`T50`/`T51` live; `T52`, `T55`,
/// `T56` from the local instance, LOT-055). No AQ answer is written by hand: a refusal that is not captured is a transport failure.
@MainActor
struct QualityAlertActionModelTests {
    typealias Support = QualityAlertAQTestSupport

    @Test func aMessageNoAQHoldsAsksForTheTitleAndCreates() async throws {
        let rig = try Support.rig(alerts: "T52-aq-alerts-empty-local.xml", create: "T53-aq-create-ok-local.txt")
        await rig.model.start(Support.context())
        // The check ran; nothing was created and the title is asked, with no notice first (#1946, legacy `:4535`).
        #expect(rig.model.prompt == Support.draft())
        #expect(await rig.transport.posts == 0)
        await rig.model.create(Support.draft(), title: "  Titre  ")
        #expect(rig.model.prompt == nil)
        #expect(await rig.transport.posts == 1)
        let body = try #require(await rig.transport.lastPostBody)
        #expect(body.hasPrefix("alerte_qualitay_id=-1&nom=Titre&topic_id=700001"))
        #expect(rig.messages.last == QualityAlertMessages.created)
    }

    @Test func aBlankTitleCreatesNothing() async throws {
        let rig = try Support.rig(alerts: "T52-aq-alerts-empty-local.xml", create: "T53-aq-create-ok-local.txt")
        await rig.create(Support.draft(), title: " \n ")
        #expect(await rig.transport.posts == 0)
    }

    @Test(arguments: ["USER3", "user4"])
    func aMessageAnAQHoldsIsRefusedBeforeAnyQuestionWhoeverRaisedIt(pseudo: String) async throws {
        // `T56`: AQ 13636 by user3 holds 700102 and 700101. Legacy refuses both the initiator and anyone else (`:4525-4528`, #1946).
        let rig = try Support.rig(alerts: "T56-aq-alerts-after-add-local.xml", create: "T55-aq-add-existing-ok-local.txt", pseudo: pseudo)
        await rig.model.start(Support.context(numreponse: 700_101))
        #expect(rig.model.prompt == nil)
        #expect(rig.messages == [QualityAlertMessages.alreadyReported] && rig.model.progress == nil)
        #expect(await rig.transport.posts == 0)
    }

    @Test func anUnreadableCheckSaysSoAndAsksNothing() async throws {
        let rig = try Support.rig(alerts: nil, create: "T53-aq-create-ok-local.txt")
        await rig.model.start(Support.context())
        #expect(rig.model.prompt == nil)
        #expect(rig.messages == [QualityAlertMessages.impossible] && rig.model.progress == nil)
    }

    @Test func anUnconfirmedCreateReadsTheTopicBeforeSayingAnything() async throws {
        // The POST gets no usable answer (no refusal is captured), the list then shows the member's report: it was recorded (`T54`).
        // The account pseudo has capitals, the service stores it lower-cased (`pseudoInitiateur="user3"`).
        let rig = try Support.rig(alerts: "T54-aq-alerts-after-create-local.xml", create: nil, pseudo: "USER3")
        await rig.create(Support.draft(numreponse: 700_101), title: "Titre")
        #expect(await rig.transport.posts == 1)
        #expect(await rig.transport.gets == 1)
        #expect(rig.messages == [QualityAlertMessages.created])
    }

    @Test func anUnconfirmedCreateTheListDoesNotShowIsNotRecordedAndNotRetriedByItself() async throws {
        let rig = try Support.rig(
            alerts: "T52-aq-alerts-empty-local.xml", create: nil
        )
        await rig.create(Support.draft(), title: "Titre")
        #expect(await rig.transport.posts == 1)
        #expect(rig.messages == [QualityAlertMessages.notRecorded])
        #expect(!QualityAlertMessages.notRecorded.contains("Réessayez"))
    }

    @Test func aThirdCreateWithinTheMinuteIsNotSentAndSaysWhy() async throws {
        // #1066: the device's write limit (2 in 90 s) refuses the third before any request; the message invites no retry.
        let rig = try Support.rig(alerts: "T52-aq-alerts-empty-local.xml", create: "T53-aq-create-ok-local.txt")
        for numreponse in [700_101, 700_102, 700_103] {
            await rig.create(Support.draft(numreponse: numreponse), title: "Titre")
        }
        #expect(await rig.transport.posts == 2)
        #expect(rig.messages == [QualityAlertMessages.created, QualityAlertMessages.created, QualityAlertMessages.tooSoon])
        #expect(!QualityAlertMessages.tooSoon.lowercased().contains("réessa"))
    }

    @Test func aSecondPickWaitsWhileTheFirstRuns() async throws {
        let rig = try Support.rig(alerts: "T52-aq-alerts-empty-local.xml", create: "T53-aq-create-ok-local.txt")
        await rig.model.start(Support.context())
        // A question is on screen: another pick is ignored.
        let before = await rig.transport.gets
        await rig.model.start(Support.context())
        #expect(await rig.transport.gets == before)
    }

    @Test func theEntryIsOfferedOnlyInAPublicTopicWithAPermalinkAndAnAccount() throws {
        let rig = try Support.rig(alerts: nil, create: nil)
        #expect(rig.model.canReport(Support.context()))
        #expect(!rig.model.canReport(Support.context(topic: nil)))
        #expect(!rig.model.canReport(Support.context(permalink: nil)))
        #expect(!rig.model.canReport(Support.context(topic: TopicID(category: .privateMessages, topic: 700_001))))
        #expect(!(try Support.rig(alerts: nil, create: nil, pseudo: "")).model.canReport(Support.context()))
    }

    @Test func aSecondPickWhileTheCheckIsStillRunningDoesNothing() async throws {
        let rig = try Support.rig(alerts: "T52-aq-alerts-empty-local.xml", create: nil)
        await rig.transport.host.holdGets()
        let first = Task { @MainActor in await rig.model.start(Support.context()) }
        while await rig.transport.gets == 0 { await Task.yield() }
        #expect(rig.model.isWorking && rig.model.progress == "Chargement de l'AQ...")
        await rig.model.start(Support.context())
        #expect(await rig.transport.gets == 1)
        await rig.transport.host.release()
        await first.value
        #expect(rig.model.prompt == Support.draft() && rig.model.progress == nil)
        #expect(await rig.transport.gets == 1)
    }

    // Each report e-mails the AQ operator, and three in a minute get the address banned (HFR-PROTOCOL §8): two taps on « Créer », one
    // report, whichever way they interleave (#1481).
    // The limit only turns a report that never leaves into a failure: no step waits for a delay.
    @Test(.timeLimit(.minutes(1))) func aDoubleTapOnCreateSendsOneReport() async throws {
        let rig = try Support.rig(alerts: "T52-aq-alerts-empty-local.xml", create: "T53-aq-create-ok-local.txt")
        await rig.transport.host.holdFirstPost()
        rig.model.prompt = Support.draft()
        let first = Task { @MainActor in await rig.model.create(Support.draft(), title: "Titre") }
        while await rig.transport.posts == 0, !Task.isCancelled { await Task.yield() }
        try #require(await rig.transport.posts == 1, "the first report leaves")
        // The first report is at the service. The question is put back, so only the send in flight can refuse the second.
        #expect(rig.model.isWorking && rig.model.prompt == nil)
        await rig.create(Support.draft(), title: "Titre")
        #expect(await rig.transport.posts == 1)
        await rig.transport.host.release()
        await first.value
        #expect(await rig.transport.posts == 1)
        #expect(rig.messages == [QualityAlertMessages.created])
    }

    @Test func aSecondTapOnceTheFirstReportIsSentSendsNothing() async throws {
        let rig = try Support.rig(alerts: "T52-aq-alerts-empty-local.xml", create: "T53-aq-create-ok-local.txt")
        await rig.create(Support.draft(), title: "Titre")
        // The sheet is still closing: its « Créer » gives the model the question already answered.
        await rig.model.create(Support.draft(), title: "Titre")
        #expect(await rig.transport.posts == 1)
        #expect(rig.messages == [QualityAlertMessages.created])
    }

    /// #1302: the key of an account whose pseudo has a space is URL-encoded; the report carries the displayed pseudo, lower-cased as
    /// legacy (`MessagesView.swift:354, 441-443` @ 87fe0d1c), and the account's own alert is found in the list by it.
    @Test func aReportCarriesTheDisplayedPseudoAndFindsItsOwnAlert() async throws {
        let store = try InMemoryCredentialStore(accounts: [Fake.account("user%20two", display: "User Two", main: true)])
        let accounts = makeModel(store: store)
        await accounts.restore()
        let services = try #require(AppEnvironment.current(of: accounts).reader.qualityAlerts)
        #expect(services.pseudo == "User Two")
        let rig = try Support.rig(
            alerts: "T54-aq-alerts-after-create-local.xml", create: nil, pseudo: services.pseudo, initiator: "user two"
        )
        await rig.create(Support.draft(numreponse: 700_101), title: "Titre")
        // "+" is a form body's space (`FormBody`).
        #expect(try #require(await rig.transport.lastPostBody).contains("&pseudo=user+two&"))
        #expect(rig.messages == [QualityAlertMessages.created])
    }

    @Test func anUnconfirmedCreateWhoseListCannotBeReadSaysItIsUnverified() async throws {
        let rig = try Support.rig(alerts: nil, create: nil)
        await rig.create(Support.draft(), title: "Titre")
        #expect(await rig.transport.posts == 1)
        #expect(rig.messages == [QualityAlertMessages.unverified])
    }
}
