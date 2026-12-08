import Testing

/// The iPhone Duo is an iOS 27 device (the minimum is 26, #1688): the tests that host the Duo's cover screen run on an iOS 27
/// simulator only, and are skipped, not failed, on an iOS 26 one. Use as `@Suite(.enabled(if: DuoSimulator.isSupported, …))`.
enum DuoSimulator {
    static var isSupported: Bool {
        if #available(iOS 27, *) { true } else { false }
    }

    /// The reason a skipped suite reports.
    static let skipReason: Comment = "The iPhone Duo exists on iOS 27 only (#1688)"
}
