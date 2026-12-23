/// How a refresh ended for a `ContentLoader` (see `ContentLoader.outcome(during:)`).
enum RefreshOutcome: Sendable {
    case updated, failed, dropped
}
