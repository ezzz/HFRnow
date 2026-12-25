import Foundation
import HFRModels
import HFRNetwork
import HFRStorage
import Observation

// Port of HFRswift/Swift/AnswerView.swift (ReplyImageInsertionView, startImageUpload :646-676) and HFRswift/Swift/ReplyService.swift
// (RehostPreferences, RehostPreferencesStore, RehostUploadedImage.formattedSnippet) @ 2440d79
// (GAP-090, GAP-091). Differences: the upload client is the engine's `RehostClient` (LOT-056); the preview rendition does not
// exist in the engine (`RehostedImage` has full, medium and mini); a failed upload never loses the composer text (it is not touched).
/// State of the image panel of the composer (LOT-102): the pick, the upload, the history and the settings.
///
/// The panel only produces a snippet: inserting it at the caret is the composer's (`ComposerFormattingModel.insert`).
@MainActor
@Observable
final class ImageUploadModel {
    /// An upload (prepare, send) is running.
    private(set) var isUploading = false
    /// Why the last upload or pick failed, in French; nil when there is nothing to report.
    private(set) var errorMessage: String?
    /// The history could not be read or written; uploads stay usable.
    private(set) var historyWarning: String?
    /// The stored history cannot be read: « Repartir de zéro » is offered (#1182).
    private(set) var historyIsUnreadable = false
    /// Uploaded images, newest first.
    private(set) var history: [RehostedImage] = []

    /// How a snippet is written (legacy `rehost_use_link`, kept under its legacy key).
    var linkMode: RehostLinkMode { didSet { services.settings.set(linkMode, for: SettingKey.rehostLinkMode) } }
    /// Longest side after downscaling (legacy `rehost_resize_before_upload`).
    var maxDimension: RehostMaxDimension { didSet { services.settings.set(maxDimension, for: SettingKey.rehostMaxDimension) } }

    private var didLoad = false
    let services: ImageUploadServices
    /// The thumbnail loader of the history (#1193), built once, on first use: each loader holds its
    /// own HTTP sessions, and SwiftUI builds a model for every `ReplyComposerView.init` but keeps only the first in its
    /// `@State`, so one built in `init` would make sessions for models nobody reads (#1249).
    @ObservationIgnored private(set) lazy var thumbnails: SmileyImageLoader = services.thumbnails()
    private let now: @Sendable () -> Date

    /// A panel over `services`; `now` dates a manual link.
    init(services: ImageUploadServices, now: @escaping @Sendable () -> Date = { Date() }) {
        self.services = services
        self.now = now
        linkMode = services.settings.value(for: SettingKey.rehostLinkMode)
        maxDimension = services.settings.value(for: SettingKey.rehostMaxDimension)
    }

    /// This build can upload (a key was injected).
    var canUpload: Bool { services.uploader != nil }

    /// Reads the remembered uploads, once per model: reopening the panel keeps what is in memory. Unreadable data is never overwritten.
    func load() async {
        guard !didLoad else { return }
        didLoad = true
        let stored = await services.history.load()
        let known = Set(history.map(\.id))
        history += stored.images.filter { !known.contains($0.id) }
        history.sort { $0.uploadedAt > $1.uploadedAt }
        historyIsUnreadable = stored.isUnreadable
        if stored.isUnreadable {
            historyWarning = "L'historique des images est illisible : les nouvelles images ne seront pas enregistrées."
        }
    }

    /// « Repartir de zéro », after the member confirmed (#1182): the unreadable history is set aside as `.corrupt` (never
    /// deleted); the images of this session stay listed, and the next uploads are remembered again.
    func discardUnreadableHistory() async {
        do {
            try await services.history.discardUnreadable()
        } catch {
            historyWarning = UnreadableDataRecovery.failure
            return
        }
        historyWarning = nil
        didLoad = false
        await load()
    }

    /// A picked image: prepared and uploaded, one at a time.
    func submit(_ source: Data) async {
        guard !isUploading else { return }
        errorMessage = nil
        guard canUpload else {
            errorMessage = Self.message(for: .notConfigured)
            return
        }
        await upload(source)
    }

    /// The picker or the camera gave nothing usable.
    func pickFailed() {
        errorMessage = "Impossible de lire cette image."
    }

    /// The text to insert for `image`, in the chosen mode.
    func snippet(for image: RehostedImage, variant: RehostImageVariant) -> String {
        image.snippet(variant: variant, mode: Self.mode(linkMode))
    }

    /// The text for a link typed by hand (legacy "URL manuelle": the full rendition), nil unless it is an `http(s)` URL with a host.
    func manualSnippet(for text: String) -> String? {
        guard let url = Self.manualURL(text) else { return nil }
        return RehostedImage(fullURL: url, uploadedAt: now()).snippet(variant: .full, mode: Self.mode(linkMode))
    }

    /// "Supprimer": forgets the entry of the list; the image stays on the host.
    func remove(_ image: RehostedImage) async {
        history.removeAll { $0.id == image.id }
        await persist { try await $0.remove(id: image.id) }
    }

    private func upload(_ source: Data) async {
        guard let uploader = services.uploader else { return }
        isUploading = true
        defer { isUploading = false }
        let preparer = services.preparer
        let dimension = maxDimension.rawValue
        do {
            let jpeg = try await Task.detached { try preparer.prepare(source, maxDimension: dimension) }.value
            let image = try await uploader.upload(jpeg: jpeg)
            history.removeAll { $0.id == image.id }
            history.insert(image, at: 0)
            await persist { try await $0.add(image) }
        } catch let error as RehostError {
            errorMessage = Self.message(for: error)
        } catch {
            errorMessage = "Impossible de préparer cette image."
        }
    }

    /// Runs one write of the store; a refusal leaves the list in memory and says so.
    private func persist(_ write: (any ImageUploadHistoryStoring) async throws -> Void) async {
        do {
            try await write(services.history)
            if historyWarning == Self.saveWarning { historyWarning = nil }
        } catch {
            historyWarning = Self.saveWarning
        }
    }

    private static let saveWarning = "L'historique des images n'a pas pu être enregistré."

    private static func mode(_ mode: RehostLinkMode) -> RehostBBCodeMode {
        RehostBBCodeMode(rawValue: mode.rawValue) ?? .imageWithLink
    }

    /// An absolute `http(s)` URL with a host, trimmed.
    static func manualURL(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              url.host()?.isEmpty == false else { return nil }
        return url
    }

    /// The French sentence of a failed upload; the host's own message is kept (it is already cut and cleared of the key).
    nonisolated static func message(for error: RehostError) -> String {
        switch error {
        case .notConfigured, .invalidBaseURL: "L'envoi d'images n'est pas disponible dans cette version."
        case .emptyImage: "Impossible de préparer cette image."
        case .network(.cancelled): "Envoi annulé."
        case .network(.offline): "Pas de connexion : l'image n'a pas été envoyée."
        case .network(.timedOut): "Délai dépassé : l'image a peut-être été envoyée, l'application n'en a pas la confirmation."
        case .network: "La connexion a échoué : l'image a peut-être été envoyée, l'application n'en a pas la confirmation."
        case .http(let code, let message), .rejected(let code, let message):
            message.map { "Erreur de l'hébergeur (\(code)) : \($0)" } ?? "Erreur de l'hébergeur (\(code))."
        case .invalidResponse: "Réponse illisible de l'hébergeur."
        case .missingImageURL: "L'hébergeur n'a pas renvoyé l'adresse de l'image."
        }
    }
}
