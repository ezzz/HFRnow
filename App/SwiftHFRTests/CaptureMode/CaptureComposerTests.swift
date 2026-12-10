#if DEBUG
import Foundation
import HFRClient
import HFRModels
@testable import HFRNetwork
import HFRStorage
import Synchronization
import Testing
@testable import SwiftHFR

/// #1878: the capture mode opens the composer and the image panel on the fixture topic, and nothing they do reaches a transport
/// other than the capture one: a send, an edit, a delete, the forum favourites, an upload and a delete of an upload.
@Suite(.serialized)
@MainActor
struct CaptureComposerTests {
    /// Counts every exchange a URL session of the account would start, and fails it at once: in the capture mode, none may start.
    private final class Tripwire: URLProtocol {
        static let hits = Mutex(0)

        override static func canInit(with request: URLRequest) -> Bool { true }
        override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            Self.hits.withLock { $0 += 1 }
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
        }

        override func stopLoading() {}
    }

    /// The account's session as `AppEnvironment.make` receives it, every exchange of it going to the tripwire.
    private static func trippedSession() -> HFRSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Tripwire.self]
        return HFRSession(cookies: [], hashCheck: nil, now: Date(), configuration: configuration, hosts: .forum)
    }

    private static let topic = TopicID(category: .forum(25), topic: 9_800_101)

    private static func url(_ text: String) throws -> URL {
        try #require(URL(string: text))
    }

    private static func composer(session: HFRSession = trippedSession()) throws -> ComposerServices {
        try #require(AppEnvironment.makeCapture(session: session, accountName: CaptureMode.accountName).composer)
    }

    private static func expectRefused(_ write: () async throws(PostingError) -> Void) async {
        do throws(PostingError) {
            try await write()
            Issue.record("a write of the capture composer succeeded")
        } catch {
            #expect(error == .formUnavailable(message: CapturePoster.notice))
        }
    }

    // MARK: - The reply button

    @Test func theFixtureTopicOffersAReply() async throws {
        let environment = AppEnvironment.makeCapture(session: Self.trippedSession(), accountName: CaptureMode.accountName)
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(Self.topic)), title: "", source: environment.topicPages)
        await reader.onAppear()
        let target = try #require(reader.replyTarget)
        #expect(target.topic == Self.topic)
        #expect(target.formURL.absoluteString == "https://forum.hardware.fr/hfr/apple/repondre-9800101-513.htm#formulaire")
        #expect(environment.composer != nil)
    }

    // MARK: - No write leaves

    @Test func noWriteOfTheComposerReachesATransport() async throws {
        let before = Tripwire.hits.withLock { $0 }
        let composer = try Self.composer()
        let poster = composer.poster
        let form = try Self.url("https://forum.hardware.fr/hfr/apple/repondre-9800101-513.htm#formulaire")
        let mpForm = try Self.url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=prive&dest=user2")
        let topicForm = try Self.url("https://forum.hardware.fr/hfr/apple/nouveau_sujet.htm")
        let edit = try #require(EditTarget(
            link: Self.url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=25&post=9800101&numreponse=9801014"),
            post: 9_801_014, topic: Self.topic
        ))
        await Self.expectRefused { () async throws(PostingError) in _ = try await poster.reply("Texte", formURL: form) }
        await Self.expectRefused { () async throws(PostingError) in
            _ = try await poster.newPrivateMessage(to: "user2", subject: "Sujet", text: "Texte", formURL: mpForm)
        }
        await Self.expectRefused { () async throws(PostingError) in _ = try await poster.newTopicOptions(formURL: topicForm) }
        await Self.expectRefused { () async throws(PostingError) in
            _ = try await poster.newTopic(subject: "Sujet", subcategory: nil, text: "Texte", formURL: topicForm)
        }
        await Self.expectRefused { () async throws(PostingError) in _ = try await poster.editPrefill(edit) }
        await Self.expectRefused { () async throws(PostingError) in
            _ = try await poster.edit("Texte", subject: nil, subcategory: nil, poll: nil, target: edit)
        }
        await Self.expectRefused { () async throws(PostingError) in _ = try await poster.delete(edit) }
        #expect(try await poster.forumSmileys(formURL: form).isEmpty)
        #expect(Tripwire.hits.withLock { $0 } == before)
    }

    @Test func theComposerOffersNothingElseThatSends() throws {
        let composer = try Self.composer()
        #expect(composer.pollVoter == nil)
        #expect(composer.topicSearcher == nil)
        #expect(composer.quoting == nil)
        #expect(composer.smileyLookups == nil)
        #expect(composer.legacyDrafts == nil)
        #expect(!composer.gif.isAvailable)
    }

    /// The smiley panel lists no forum favourite and no own smiley, and reads them without any exchange.
    @Test func theSmileyPanelFetchesNothing() async throws {
        let before = Tripwire.hits.withLock { $0 }
        let composer = try Self.composer()
        let panel = composer.smileyPanel(formURL: try Self.url("https://forum.hardware.fr/hfr/apple/repondre-9800101-513.htm"))
        #expect(panel.search == nil)
        #expect(panel.ownSmileys == nil)
        let favourites = try #require(panel.forumFavorites)
        #expect(await favourites() == [])
        #expect(Tripwire.hits.withLock { $0 } == before)
    }

    /// The device's drafts and smiley lists are never read nor written by a capture: its stores are its own, in memory.
    @Test func theStoresAreNotTheDevices() throws {
        let composer = try Self.composer()
        #expect(composer.drafts !== ComposerServices.liveDrafts)
        #expect(composer.smileyFavorites !== ComposerServices.liveSmileyFavorites)
        #expect(composer.smileySearchHistory !== ComposerServices.liveSmileySearchHistory)
    }

    // MARK: - No upload leaves

    @Test func anUploadIsRefusedBeforeAnythingIsSent() async throws {
        let upload = try Self.composer().imageUpload
        let uploader = try #require(upload.uploader, "the image panel offers an upload")
        #expect(!(uploader is RehostClient))
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xD9])
        await #expect(throws: RehostError.notConfigured) { try await uploader.upload(jpeg: jpeg) }
        await #expect(throws: RehostError.notConfigured) { try await uploader.upload(jpeg: jpeg, retention: .unlimited) }
        let link = try #require(RehostDeleteLink("https://images.example/image/abc/delete/token", host: "images.example"))
        #expect(await uploader.delete(link, of: try Self.url("https://images.example/abc.jpg")) == .refused)
    }

    /// No thumbnail host, an empty history in memory and delete links in memory: the panel never downloads nor reads the Keychain.
    @Test func theImagePanelKeepsNothingOfTheDevice() async throws {
        let upload = try Self.composer().imageUpload
        #expect(upload.thumbnailHost == nil)
        #expect(upload.history is LiveImageUploadHistory)
        #expect((upload.history as? LiveImageUploadHistory)?.store !== ImageUploadServices.liveHistory.store)
        let stored = await upload.history.load()
        #expect(stored.images.isEmpty && !stored.isUnreadable)
        #expect(upload.deleteLinks is InMemoryUploadDeleteLinks)
    }

    /// Accepting notice N1, choosing a link mode or a maximum dimension in a capture leaves the device's defaults as they were, so a
    /// later normal launch still asks N1 and keeps the member's choices (review of #1879).
    @Test func theImagePanelSettingsAreNotTheDevices() throws {
        let device = UserDefaultsSettingsStore()
        let keys = [ImageUploadModel.noticeKey, "rehost_use_link", "rehost_resize_before_upload"]
        let before = keys.map { device.rawValue(forKey: $0) }
        defer {
            for (key, value) in zip(keys, before) {
                if let value { device.setRawValue(value, forKey: key) } else { device.removeValue(forKey: key) }
            }
        }
        let composer = try Self.composer()
        let model = ImageUploadModel(services: composer.imageUpload)
        model.linkMode = model.linkMode == .linkOnly ? .imageNoLink : .linkOnly
        model.maxDimension = model.maxDimension == .px400 ? .px600 : .px400
        // The write `acceptNotice()` makes once the member accepts N1.
        composer.imageUpload.settings.setRawValue(.bool(true), forKey: ImageUploadModel.noticeKey)
        #expect(keys.map { device.rawValue(forKey: $0) } == before)
        #expect(!(composer.imageUpload.settings is UserDefaultsSettingsStore))
        #expect(!(composer.gif.settings is UserDefaultsSettingsStore))
    }
}
#endif
