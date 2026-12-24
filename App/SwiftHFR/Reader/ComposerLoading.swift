// Port of HFRswift/Swift/MessagesView.swift (`ComposerPrefillMode.loadingLabel`, :2971-2985) @ 87fe0d1c (#2051).
/// What HFR is asked for before a composer opens over the reader.
enum ComposerLoading: Equatable, Sendable {
    case quote
    case forumReply
    case edit

    /// Legacy's words, its spelling included.
    var label: String {
        switch self {
        case .quote: "Chargement de la citation..."
        case .forumReply: "Chargement de la réponse..."
        case .edit: "Chargement de l'edition..."
        }
    }
}
