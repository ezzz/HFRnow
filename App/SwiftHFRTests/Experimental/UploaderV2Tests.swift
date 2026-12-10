import Foundation
import HFRModels
import HFRNetwork
import HFRStorage
import Security
@testable import SwiftHFR
import Synchronization
import Testing

/// Records the retention of each upload and answers with the next scripted result; deletes answer `deletion`.
private final class RetentionUploader: ImageUploading {
    private struct Log {
        var uploads: [RehostUpload]
        var retentions: [RehostRetention?] = []
        var deletes: [URL] = []
    }

    private let state: Mutex<Log>
    private let deletion: RehostDeletion

    init(_ uploads: [RehostUpload], deletion: RehostDeletion = .deleted) {
        state = Mutex(Log(uploads: uploads))
        self.deletion = deletion
    }

    /// `nil` for an upload through the default path (`upload(jpeg:)`).
    var retentions: [RehostRetention?] { state.withLock { $0.retentions } }
    var deletedImages: [URL] { state.withLock { $0.deletes } }

    func upload(jpeg: Data) async throws(RehostError) -> RehostedImage {
        state.withLock { $0.retentions.append(nil) }
        return try next().image
    }

    func upload(jpeg: Data, retention: RehostRetention) async throws(RehostError) -> RehostUpload {
        state.withLock { $0.retentions.append(retention) }
        return try next()
    }

    func delete(_ link: RehostDeleteLink, of imageURL: URL) async -> RehostDeletion {
        state.withLock { $0.deletes.append(imageURL) }
        return deletion
    }

    private func next() throws(RehostError) -> RehostUpload {
        guard let upload = state.withLock({ $0.uploads.isEmpty ? nil : $0.uploads.removeFirst() }) else { throw .invalidResponse }
        return upload
    }
}

/// A history in memory that keeps removals, as the engine store does (#966).
private final class RemovingHistory: ImageUploadHistoryStoring {
    private let state: Mutex<(images: [RehostedImage], removed: [String])>

    init(_ images: [RehostedImage] = [], removed: [String] = []) { state = Mutex((images, removed)) }

    var images: [RehostedImage] { state.withLock { $0.images } }

    func load() async -> (images: [RehostedImage], isUnreadable: Bool) { (images, false) }
    func add(_ image: RehostedImage) async throws { state.withLock { $0.images.insert(image, at: 0) } }
    func remove(id: String) async throws {
        state.withLock {
            $0.images.removeAll { $0.id == id }
            $0.removed.append(id)
        }
    }
    func discardUnreadable() async throws {}
    func eraseAll() async throws { state.withLock { $0 = ([], []) } }
    func removedIDs() async -> [String] { state.withLock { $0.removed } }
}

private struct SamePreparer: ImagePreparing {
    func prepare(_ source: Data, maxDimension: Int) throws(ImagePreparationError) -> Data { source }
}

// Far ahead, so the clean-up `load()` runs with the real clock finds nothing stale.
private let start = Date(timeIntervalSince1970: 4_102_444_800)

private func image(_ name: String, expiresIn seconds: TimeInterval? = nil, retention: RehostRetention? = nil) -> RehostedImage {
    RehostedImage(
        fullURL: URL(string: "https://img.example/images/\(name).jpg") ?? URL(fileURLWithPath: "/"), uploadedAt: start,
        expiresAt: seconds.map { start.addingTimeInterval($0) }, expiration: retention?.code
    )
}

private func deleteLink(_ name: String) -> RehostDeleteLink? {
    RehostDeleteLink("https://img.example/image/\(name)/delete/secret-\(name)", host: "img.example")
}

@MainActor
private func model(
    _ uploader: RetentionUploader, history: RemovingHistory = RemovingHistory(), links: InMemoryUploadDeleteLinks,
    isOn: Bool = true
) -> ImageUploadModel {
    let services = ImageUploadServices(
        uploader: uploader, hostName: "img.example", preparer: SamePreparer(), history: history,
        settings: InMemorySettingsStore([ImageUploadModel.noticeKey: .bool(true)]), deleteLinks: links
    )
    let model = ImageUploadModel(services: services)
    model.uploaderV2.isOn = isOn
    return model
}

/// « Uploader img3 v2 » (#1754): the retention at upload, the delete link's life, and the delete.
@MainActor
struct UploaderV2ModelTests {
    @Test func theOptionIsOffByDefaultAndExplainsWhatTravels() {
        #expect(!ExperimentalSettings(store: InMemorySettingsStore()).isOn(.uploaderV2))
        #expect(ExperimentalFeature.uploaderV2.theme == .composer)
        #expect(UploaderV2.explanation.contains("trousseau iCloud"), "ADR 0013 Amendment 8: the option says what travels")
        #expect(UploaderV2State().retention == .unlimited, "« Sans limite » by default")
    }

    @Test func onTheRetentionIsSentAndTheLinkKeptOutOfTheHistory() async throws {
        let uploaded = image("a", expiresIn: 7 * 86_400, retention: .week1)
        let uploader = RetentionUploader([RehostUpload(image: uploaded, deleteLink: deleteLink("a"))])
        let links = InMemoryUploadDeleteLinks()
        let history = RemovingHistory()
        let model = model(uploader, history: history, links: links)
        model.uploaderV2.retention = .week1
        await model.submit(Data([1]))
        #expect(uploader.retentions == [.week1])
        #expect(history.images == [uploaded])
        #expect(links.storedIDs == [uploaded.id])
        #expect(model.uploaderV2.idsWithLinks == [uploaded.id])
        let stored = try JSONEncoder().encode(history.images)
        #expect(stored.range(of: Data("delete".utf8)) == nil, "the history never carries the link")
    }

    @Test func offNothingChanges() async {
        let uploader = RetentionUploader([RehostUpload(image: image("a"), deleteLink: deleteLink("a"))])
        let links = InMemoryUploadDeleteLinks()
        let model = model(uploader, links: links, isOn: false)
        model.uploaderV2.retention = .minutes5
        await model.submit(Data([1]))
        #expect(uploader.retentions == [nil], "the default upload path, no retention")
        #expect(links.storedIDs.isEmpty)
    }

    @Test func removingAnEntryDropsItsLinkWhateverTheOptionAndSaysSo() async throws {
        let entry = image("a")
        let links = InMemoryUploadDeleteLinks()
        try links.save(try #require(deleteLink("a")), for: entry.id)
        let model = model(RetentionUploader([]), history: RemovingHistory([entry]), links: links, isOn: false)
        await model.load()
        #expect(model.removalMessage(for: entry) == UploaderV2.removalWithLinkMessage)
        #expect(model.removalMessage(for: image("b")) == ImageUploadModel.removalMessage)
        await model.confirmRemoval(entry)
        #expect(links.storedIDs.isEmpty)
    }

    /// Amendment 8: the links of kept removals (merged from another device) and of uploads expired for over a day go at each
    /// opening; an image expired less than a day ago keeps its link.
    @Test func openingThePanelTidiesTheLinks() async throws {
        let recent = image("recent", expiresIn: -3_600)
        let old = image("old", expiresIn: -(UploaderV2.expiredLinkMargin + 60))
        let alive = image("alive", expiresIn: 3_600)
        let links = InMemoryUploadDeleteLinks()
        for (entry, name) in [(recent, "recent"), (old, "old"), (alive, "alive")] {
            try links.save(try #require(deleteLink(name)), for: entry.id)
        }
        try links.save(try #require(deleteLink("gone")), for: "removed-elsewhere")
        let history = RemovingHistory([recent, old, alive], removed: ["removed-elsewhere"])
        let model = model(RetentionUploader([]), history: history, links: links)
        await model.load()
        #expect(!links.storedIDs.contains("removed-elsewhere"), "a merged removal's link goes even with no entry here")
        await model.tidyDeleteLinks(now: start)
        #expect(links.storedIDs == [recent.id, alive.id])
        #expect(model.uploaderV2.idsWithLinks == [recent.id, alive.id])
    }

    /// The model lives as long as the composer: each opening starts again at « Sans limite » and tidies the links.
    @Test func reopeningThePanelResetsTheRetentionAndTidiesAgain() async throws {
        let entry = image("a")
        let links = InMemoryUploadDeleteLinks()
        let history = RemovingHistory([entry])
        let model = model(RetentionUploader([]), history: history, links: links)
        await model.open()
        model.uploaderV2.retention = .minutes5
        try links.save(try #require(deleteLink("gone")), for: "removed-meanwhile")
        try await history.remove(id: "removed-meanwhile")
        await model.open()
        #expect(model.uploaderV2.retention == .unlimited)
        #expect(!links.storedIDs.contains("removed-meanwhile"))
    }

    @Test func aDeleteSeenToSucceedDropsTheLinkAndTheEntry() async throws {
        let entry = image("a", expiresIn: 86_400 * 365 * 10)
        let links = InMemoryUploadDeleteLinks()
        try links.save(try #require(deleteLink("a")), for: entry.id)
        let history = RemovingHistory([entry])
        let uploader = RetentionUploader([], deletion: .deleted)
        let model = model(uploader, history: history, links: links)
        await model.load()
        #expect(model.canDelete(entry, at: start))
        model.requestDeletion(entry)
        await model.confirmDeletion(entry)
        #expect(uploader.deletedImages == [entry.fullURL])
        #expect(links.storedIDs.isEmpty && history.images.isEmpty && model.history.isEmpty)
        #expect(await history.removedIDs() == [entry.id], "a removal, so the other devices drop it too")
        #expect(model.uploaderV2.notice == UploaderV2.deletedNotice)
    }

    @Test func anUnconfirmedDeleteKeepsEverything() async throws {
        let entry = image("a")
        let links = InMemoryUploadDeleteLinks()
        try links.save(try #require(deleteLink("a")), for: entry.id)
        let model = model(RetentionUploader([], deletion: .unconfirmed), history: RemovingHistory([entry]), links: links)
        await model.load()
        await model.confirmDeletion(entry)
        #expect(links.storedIDs == [entry.id] && model.history == [entry])
        #expect(model.uploaderV2.notice == UploaderV2.unconfirmedMessage)
    }

    /// #1786: « Repartir de zéro » reloads the history of an open panel; it is not an opening, so the retention the member
    /// chose stays (it used to go back to « Sans limite » with the reload, the next upload then lasting for ever).
    @Test func startingFromScratchOnAnOpenPanelKeepsTheRetention() async {
        let model = model(RetentionUploader([]), history: RemovingHistory([image("a")]), links: InMemoryUploadDeleteLinks())
        await model.open()
        model.uploaderV2.retention = .minutes5
        await model.discardUnreadableHistory()
        #expect(model.uploaderV2.retention == .minutes5)
        // Reopening the panel still starts at « Sans limite ».
        await model.open()
        #expect(model.uploaderV2.retention == .unlimited)
    }

    /// #1786: a build without key (no uploader) or without a host name offers no delete, and says the link is not available
    /// (`confirmDeletion` asked anyway, say by a stale dialog): nothing is requested, nothing is dropped.
    @Test(arguments: [false, true])
    func aBuildWithoutKeyOrHostOffersNoDeleteAndSaysTheLinkIsNotAvailable(hasUploader: Bool) async throws {
        let entry = image("a", expiresIn: 86_400 * 365 * 10)
        let links = InMemoryUploadDeleteLinks()
        try links.save(try #require(deleteLink("a")), for: entry.id)
        let history = RemovingHistory([entry])
        let uploader = RetentionUploader([], deletion: .deleted)
        let services = ImageUploadServices(
            uploader: hasUploader ? uploader : nil, hostName: hasUploader ? nil : "img.example", preparer: SamePreparer(),
            history: history, settings: InMemorySettingsStore(), deleteLinks: links
        )
        let model = ImageUploadModel(services: services)
        model.uploaderV2.isOn = true
        await model.load()
        #expect(model.uploaderV2.idsWithLinks == [entry.id], "the link is on this device")
        #expect(!model.canDelete(entry, at: start))
        await model.confirmDeletion(entry)
        #expect(model.uploaderV2.notice == UploaderV2.noLinkMessage)
        #expect(uploader.deletedImages.isEmpty)
        #expect(links.storedIDs == [entry.id] && history.images == [entry] && model.history == [entry])
        #expect(!model.uploaderV2.isDeleting)
    }

    @Test func noDeleteIsOfferedOffWithoutALinkOrOnceExpired() async throws {
        let entry = image("a", expiresIn: 60)
        let links = InMemoryUploadDeleteLinks()
        let model = model(RetentionUploader([]), history: RemovingHistory([entry]), links: links)
        await model.load()
        #expect(!model.canDelete(entry, at: start), "no link on this device")
        try links.save(try #require(deleteLink("a")), for: entry.id)
        await model.tidyDeleteLinks(now: start)
        #expect(model.canDelete(entry, at: start))
        #expect(!model.canDelete(entry, at: start.addingTimeInterval(61)), "expired")
        model.uploaderV2.isOn = false
        #expect(!model.canDelete(entry, at: start))
    }
}

/// Records the queries the store sends; answers a scripted status.
private final class RecordingKeychainCalls: UploadDeleteLinkKeychainCalls {
    struct Call: @unchecked Sendable {
        let name: String
        let query: [String: Any]
        let attributes: [String: Any]
    }

    private let state = Mutex<[Call]>([])
    private let updateStatus: OSStatus
    private let listed: [String]

    init(updateStatus: OSStatus = errSecItemNotFound, listed: [String] = []) {
        self.updateStatus = updateStatus
        self.listed = listed
    }

    var calls: [Call] { state.withLock { $0 } }

    func copyMatching(_ query: [String: Any]) -> (status: OSStatus, result: AnyObject?) {
        state.withLock { $0.append(Call(name: "copy", query: query, attributes: [:])) }
        let rows = listed.map { [kSecAttrAccount as String: $0] } as NSArray
        return (errSecSuccess, rows)
    }

    func add(_ attributes: [String: Any]) -> OSStatus {
        state.withLock { $0.append(Call(name: "add", query: [:], attributes: attributes)) }
        return errSecSuccess
    }

    func update(_ query: [String: Any], _ attributes: [String: Any]) -> OSStatus {
        state.withLock { $0.append(Call(name: "update", query: query, attributes: attributes)) }
        return updateStatus
    }

    func delete(_ query: [String: Any]) -> OSStatus {
        state.withLock { $0.append(Call(name: "delete", query: query, attributes: [:])) }
        return errSecItemNotFound
    }
}

/// The Keychain item of ADR 0013 Amendment 8: synchronizable, `AfterFirstUnlock`, named by a hash, the link in the value only.
struct UploadDeleteLinkStoreTests {
    private static let id = "https://img.example/images/a.jpg|1796708160.0"

    @Test func anItemIsSynchronizableAndNamedByAHashOfTheUpload() throws {
        let calls = RecordingKeychainCalls()
        let store = KeychainUploadDeleteLinks(service: "test.service", calls: calls)
        let link = try #require(deleteLink("a"))
        try store.save(link, for: Self.id)
        let add = try #require(calls.calls.last { $0.name == "add" })
        #expect(add.attributes[kSecAttrSynchronizable as String] as? Bool == true)
        #expect(add.attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlock as String)
        #expect(add.attributes[kSecAttrService as String] as? String == "test.service")
        let account = try #require(add.attributes[kSecAttrAccount as String] as? String)
        #expect(account.hasPrefix("rehost.delete.v1.") && account.count == "rehost.delete.v1.".count + 64)
        #expect(account == UploadDeleteLinkItem.account(for: Self.id))
        #expect(!account.contains("img.example"), "the attribute does not carry the upload's URL")
        let value = try #require(add.attributes[kSecValueData as String] as? Data)
        #expect(UploadDeleteLinkItem.decode(value, host: "img.example") == link)
        for (key, attribute) in add.attributes where key != kSecValueData as String {
            #expect(!"\(attribute)".contains("secret-a"), "only the value holds the link")
        }
    }

    @Test func everyQueryNamesTheSynchronizableItems() throws {
        let calls = RecordingKeychainCalls(listed: [UploadDeleteLinkItem.account(for: Self.id), "hfr.accounts.sync.v1"])
        let store = KeychainUploadDeleteLinks(service: "test.service", calls: calls)
        #expect(try store.ids(withLinks: [Self.id, "other"]) == [Self.id])
        try store.remove(for: Self.id)
        #expect(calls.calls.allSatisfy { ($0.query[kSecAttrSynchronizable as String] as? Bool) == true })
        #expect(calls.calls.last?.name == "delete")
    }

    @Test func aValueOfAnotherVersionOrHostIsNotRead() throws {
        let link = try #require(deleteLink("a"))
        let value = UploadDeleteLinkItem.encode(link)
        #expect(UploadDeleteLinkItem.decode(value, host: "other.example") == nil)
        let later = Data(#"{"version":2,"deleteURL":"https://img.example/image/a/delete/t"}"#.utf8)
        #expect(UploadDeleteLinkItem.decode(later, host: "img.example") == nil)
    }

    @Test func aFailureCarriesTheStatusOnly() {
        let error = UploadDeleteLinkError(status: errSecInteractionNotAllowed)
        #expect(String(describing: error) == "UploadDeleteLinkError(status: \(errSecInteractionNotAllowed))")
    }
}

/// « Effacer l'historique des uploads et ses liens » (#1754, ADR 0013 Amendment 8).
struct UploadHistoryEraserTests {
    @Test func theEraseDeletesEveryLinkOrphansIncludedAndTheHistory() async throws {
        let links = InMemoryUploadDeleteLinks()
        let kept = image("a")
        try links.save(try #require(deleteLink("a")), for: kept.id)
        try links.save(try #require(deleteLink("orphan")), for: "an-upload-no-history-lists")
        let history = RemovingHistory([kept], removed: ["older"])
        let outcome = await UploadHistoryEraser(links: links, history: history, synced: nil).erase()
        #expect(outcome == .erased)
        #expect(links.storedIDs.isEmpty)
        let removed = await history.removedIDs()
        #expect(history.images.isEmpty && removed.isEmpty)
    }

    /// One `SecItemDelete` on the links' own service, synchronizable, with no account: every link, no value read, and never
    /// the account copy of LOT-173 (service = the bundle identifier).
    @Test func theKeychainEraseIsOneCallOnTheLinksOwnService() throws {
        let calls = RecordingKeychainCalls()
        let service = KeychainUploadDeleteLinks.service(bundleIdentifier: "app.bundle")
        #expect(service == "app.bundle.rehost.delete")
        try KeychainUploadDeleteLinks(service: service, calls: calls).removeAll()
        let call = try #require(calls.calls.only)
        #expect(call.name == "delete")
        #expect(call.query[kSecAttrService as String] as? String == "app.bundle.rehost.delete")
        #expect(call.query[kSecAttrSynchronizable as String] as? Bool == true)
        #expect(call.query[kSecAttrAccount as String] == nil && call.query[kSecReturnData as String] == nil)
    }

    @Test func theConfirmationSaysTheImagesStayOnlineAndCanNoLongerBeDeleted() {
        #expect(UploadHistoryEraseButton.message.contains("restent en ligne"))
        #expect(UploadHistoryEraseButton.message.contains("ne pourront plus être supprimées"))
    }
}

private extension Array {
    /// The single element, nil otherwise.
    var only: Element? { count == 1 ? first : nil }
}
