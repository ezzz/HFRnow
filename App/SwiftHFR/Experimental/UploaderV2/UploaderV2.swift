import Foundation
import HFRModels
import HFRNetwork

// New in SwiftHFR (#1754, FEAT-022 option B, operator 2026-12-07): legacy's uploader sends no retention and keeps no delete link
// (`ReplyService.swift:1958-2093` @ 87fe0d1c, `Img3ReplyImageUploadService`). Off, the panel is the default one, unchanged.
/// « Uploader img3 v2 », behind Réglages › Expérimental (#1754): a retention chosen at upload, the remaining lifetime in the
/// history, and a delete through the host's link, kept in the iCloud Keychain (ADR 0013 Amendment 8).
enum UploaderV2 {
    /// The switch's label.
    static let title = "Uploader img3 v2"

    /// What the switch changes, shown under the ⓘ; it says what travels (ADR 0013 Amendment 8).
    static let explanation = "Choisis à l’envoi combien de temps l’hébergeur garde l’image (sans limite par défaut) ; l’historique "
        + "montre le temps restant et permet de supprimer une image de l’hébergeur. Les liens de suppression des images envoyées "
        + "sont gardés dans le trousseau iCloud et suivent ton identifiant Apple. Désactivé : l’envoi de l’app historique, sans "
        + "durée de conservation."

    /// Shown under the retention choice when a limit is chosen.
    static let retentionWarning = "Passé ce délai, l’hébergeur supprime l’image : elle disparaît de tous les messages qui "
        + "l’affichent. Une durée courte casse les messages que tu postes avec."

    /// The removal confirmation when the entry has a delete link: removing it gives the link up.
    static let removalWithLinkMessage = "Seule l'entrée de la liste est retirée. L'image reste en ligne chez l'hébergeur "
        + "et ne pourra plus être supprimée depuis l'application."

    /// The delete confirmation's title and text: a GET of the link deletes at once, with no confirmation of the host's
    /// (FEAT-022 D4), so the app asks.
    static let deleteTitle = "Supprimer l’image de l’hébergeur ?"
    static let deleteMessage = "L’image est supprimée définitivement de l’hébergeur et disparaît de tous les messages qui "
        + "l’affichent."
    /// The swipe button and its VoiceOver text (#1869): it deletes from the host, unlike « Retirer de la liste ».
    static let deleteActionTitle = "Supprimer de l’hébergeur"
    static let deleteActionAccessibilityLabel = "Supprimer l’image de l’hébergeur, définitivement"
    static let deletedNotice = "Image supprimée de l’hébergeur."
    static let unconfirmedMessage = "La suppression n’a pas pu être confirmée : l’image est peut-être encore en ligne."
    static let noLinkMessage = "Le lien de suppression de cette image n’est pas disponible sur cet appareil."

    /// How long after its expiry a link is kept: the host deleted expired images within about 3 minutes (FEAT-022 W1), and the
    /// margin keeps a clock running ahead from deleting, on every device, the link of an image still online (Amendment 8).
    static let expiredLinkMargin: TimeInterval = 24 * 3_600

    /// Whether a link kept for `image` is useless at `now`: its expiry passed more than a day ago.
    static func linkIsStale(_ image: RehostedImage, at now: Date) -> Bool {
        guard let expiresAt = image.expiresAt else { return false }
        return now.timeIntervalSince(expiresAt) > expiredLinkMargin
    }
}

/// The thumbnail of a history row (#1869).
extension UploaderV2 {
    /// How the row's thumbnail load stands.
    enum ThumbnailLoad: Equatable { case loading, loaded, failed }

    /// What stands in for a thumbnail that is not there, and says why.
    enum ThumbnailPlaceholder: Equatable {
        case expired, unavailable

        var text: String { self == .expired ? "Expirée" : "Indisponible" }
        var accessibilityLabel: String {
            self == .expired ? "Image expirée, supprimée par l’hébergeur" : "Miniature indisponible"
        }
    }

    /// The viewer's caption: the size when the host gave it, and the full-size link, so the member checks what the history holds.
    static func viewerCaption(for image: RehostedImage) -> String {
        let link = image.fullURL.absoluteString
        guard let width = image.width, let height = image.height else { return link }
        return "\(width) × \(height) px · \(link)"
    }

    /// The placeholder, nil when the thumbnail is showing or still loading. An expired image says so first: the host deleted it,
    /// whatever the load did.
    static func placeholder(for image: RehostedImage, load: ThumbnailLoad, at now: Date) -> ThumbnailPlaceholder? {
        if image.lifetime(at: now) == .expired { return .expired }
        return load == .failed ? .unavailable : nil
    }

    /// What a tap on the thumbnail opens: the full-size hosted image, nil once it expired (the host no longer has it). The
    /// viewer asks through the app's image policy (cookie-less, host table) and, in the panel, only the upload host, never a request
    /// of the row's own.
    static func viewerImage(for image: RehostedImage, at now: Date) -> GalleryImage? {
        guard image.lifetime(at: now) != .expired else { return nil }
        return GalleryImage(
            shown: image.url(for: .mini), full: image.fullURL, allowsThirdParty: true, caption: viewerCaption(for: image)
        )
    }
}

/// The state « Uploader img3 v2 » adds to the image panel (#1754).
struct UploaderV2State {
    /// The option is on: the view sets it from `ExperimentalSettings`.
    var isOn = false
    /// The retention of the next uploads; « Sans limite » each time the panel opens.
    var retention: RehostRetention = .unlimited
    /// The uploads of the history whose delete link this device holds.
    var idsWithLinks: Set<String> = []
    /// The upload the delete confirmation is shown for.
    var pendingDeletion: RehostedImage?
    /// A delete is running.
    var isDeleting = false
    /// What the last delete did, in French; nil when there is nothing to say.
    var notice: String?
}

extension ImageUploadModel {
    /// The removal confirmation of `image`: the default text, or the one that says the delete link goes too.
    func removalMessage(for image: RehostedImage) -> String {
        uploaderV2.idsWithLinks.contains(image.id) ? UploaderV2.removalWithLinkMessage : Self.removalMessage
    }

    /// Whether the history offers « Supprimer de l'hébergeur » for `image` at `now`: the option, a link on this device, and an
    /// image not yet expired.
    func canDelete(_ image: RehostedImage, at now: Date) -> Bool {
        uploaderV2.isOn && services.uploader != nil && services.hostName != nil && uploaderV2.idsWithLinks.contains(image.id)
            && image.lifetime(at: now) != .expired
    }

    /// The user asked to delete `image` from the host: the confirmation comes first.
    func requestDeletion(_ image: RehostedImage) {
        uploaderV2.notice = nil
        uploaderV2.pendingDeletion = image
    }

    /// The user backed out.
    func cancelDeletion() {
        uploaderV2.pendingDeletion = nil
    }

    /// The user confirmed (the image the dialog was shown for): one GET of the link, then the image's 404 as the proof. Deleted:
    /// the link and the entry go. Otherwise nothing changes and the user is told the image may still be online.
    func confirmDeletion(_ image: RehostedImage) async {
        uploaderV2.pendingDeletion = nil
        guard !uploaderV2.isDeleting else { return }
        guard let uploader = services.uploader, let host = services.hostName else {
            uploaderV2.notice = UploaderV2.noLinkMessage
            return
        }
        let links = services.deleteLinks
        let id = image.id
        guard let link = await Task.detached(operation: { try? links.link(for: id, host: host) }).value else {
            uploaderV2.notice = UploaderV2.noLinkMessage
            return
        }
        uploaderV2.isDeleting = true
        defer { uploaderV2.isDeleting = false }
        switch await uploader.delete(link, of: image.fullURL) {
        case .deleted:
            await forgetDeleteLink(of: id)
            await dropDeleted(image)
            uploaderV2.notice = UploaderV2.deletedNotice
        case .unconfirmed, .refused:
            uploaderV2.notice = UploaderV2.unconfirmedMessage
        }
    }

    /// Keeps the delete link of a fresh upload; a Keychain failure leaves the upload without a link, never undoes it.
    func keepDeleteLink(_ link: RehostDeleteLink, for id: String) async {
        let links = services.deleteLinks
        let saved = await Task.detached { (try? links.save(link, for: id)) != nil }.value
        if saved { uploaderV2.idsWithLinks.insert(id) }
    }

    /// Deletes the link of `id`, on every device of the iCloud Keychain.
    func forgetDeleteLink(of id: String) async {
        let links = services.deleteLinks
        _ = await Task.detached { try? links.remove(for: id) }.value
        uploaderV2.idsWithLinks.remove(id)
    }

    /// The clean-up of ADR 0013 Amendment 8, whatever the option's state: the links of every removal the history keeps (its
    /// own and the merged ones, retried at each opening) and of uploads expired for more than a day go; then the panel learns
    /// which uploads still have one.
    func tidyDeleteLinks(now: Date = Date()) async {
        let removed = await services.history.removedIDs()
        let stale = history.filter { UploaderV2.linkIsStale($0, at: now) }.map(\.id)
        let ids = history.map(\.id)
        let links = services.deleteLinks
        uploaderV2.idsWithLinks = await Task.detached {
            for id in removed + stale { try? links.remove(for: id) }
            return (try? links.ids(withLinks: ids)) ?? []
        }.value
    }
}
