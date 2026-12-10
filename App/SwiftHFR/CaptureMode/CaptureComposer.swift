#if DEBUG
import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage

extension ComposerServices {
    /// The composer of the capture mode (#1878): it opens, with the image panel and the smiley picker, so the screenshots can show
    /// them, but nothing it does leaves the device. Every write is refused at once by `CapturePoster` before any request is built,
    /// an upload by `CaptureUploader`; there is no quote, vote, topic search, forum smiley lookup nor GIF search. Drafts, smiley
    /// favourites, the smiley search history, the upload history and the image and GIF panels' settings live in memory, so the
    /// device's own are never read nor changed and every capture starts from the same empty state. The smileys' images go through
    /// the reader's default transport, which is `CaptureTransport` in this mode (`ReaderImageFetcher.sharedTransport`).
    static func capture(account: String) -> ComposerServices {
        ComposerServices(
            poster: CapturePoster(), drafts: DraftStore(persistence: InMemoryDraftPersistence()), account: account,
            smileyFavorites: AppSmileyFavoritesStore(persistence: InMemorySmallStorePersistence()),
            smileySearchHistory: SmileySearchHistoryStore(persistence: InMemorySmallStorePersistence()),
            imageUpload: .capture(), gif: GifServices(client: nil, hostName: nil, settings: InMemorySettingsStore())
        )
    }
}

extension ImageUploadServices {
    /// The image panel of the capture mode (#1878): an uploader that refuses at once, an empty history in memory, the delete
    /// links in memory (never the Keychain), its settings in memory (notice N1, link mode and dimension never reach the device's
    /// defaults), and no host, so no thumbnail is ever asked for (`thumbnailHost` is nil).
    static func capture() -> ImageUploadServices {
        ImageUploadServices(
            uploader: CaptureUploader(), hostName: nil, preparer: ImageIOPreparer(),
            history: LiveImageUploadHistory(store: RehostUploadHistoryStore(persistence: InMemorySmallStorePersistence())),
            settings: InMemorySettingsStore(), configuredHost: nil, deleteLinks: InMemoryUploadDeleteLinks()
        )
    }
}

/// The poster of the capture mode (#1878): every write fails before anything is built or sent, with a sentence that says so; the
/// forum favourites are none. It holds no session, so it cannot reach the forum.
struct CapturePoster: ReplyPosting {
    /// What the composer shows after a send: `formUnavailable` carries it as the forum's own sentence.
    static let notice = "Mode capture : rien n’est envoyé au forum."
    private static let refusal = PostingError.formUnavailable(message: notice)

    func reply(_ text: String, formURL: URL) async throws(PostingError) -> PostingResult { throw Self.refusal }

    func newPrivateMessage(to recipient: String, subject: String, text: String, formURL: URL)
        async throws(PostingError) -> PostingResult { throw Self.refusal }

    func newTopicOptions(formURL: URL) async throws(PostingError) -> NewTopicOptions { throw Self.refusal }

    func newTopic(subject: String, subcategory: String?, text: String, formURL: URL) async throws(PostingError) -> PostingResult {
        throw Self.refusal
    }

    func forumSmileys(formURL: URL) async throws(PostingError) -> [ForumSmiley] { [] }

    func editPrefill(_ target: EditTarget) async throws(PostingError) -> EditPrefill { throw Self.refusal }

    func edit(_ text: String, subject: String?, subcategory: String?, poll: PollDraft?, target: EditTarget)
        async throws(PostingError) -> PostingResult { throw Self.refusal }

    func delete(_ target: EditTarget) async throws(PostingError) -> PostingResult { throw Self.refusal }
}

/// The uploader of the capture mode (#1878): it refuses as a build without a key does, before anything is sent.
struct CaptureUploader: ImageUploading {
    func upload(jpeg: Data) async throws(RehostError) -> RehostedImage { throw .notConfigured }

    func upload(jpeg: Data, retention: RehostRetention) async throws(RehostError) -> RehostUpload { throw .notConfigured }

    func delete(_ link: RehostDeleteLink, of imageURL: URL) async -> RehostDeletion { .refused }
}
#endif
