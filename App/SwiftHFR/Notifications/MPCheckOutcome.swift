/// How a background MP check ended (LOT-140), for tests and the log; it never carries a pseudo, a subject or a count.
enum MPCheckOutcome: Sendable, Equatable {
    /// No account is stored, or the store could not be read.
    case noAccount
    /// The ledger could not be written.
    case ledgerUnwritable
    /// The forum gave no count: logged out, an unknown page, an expired session or a failure. Nothing was recorded.
    case noInformation
    /// The forum was read; `notifications` were shown.
    case checked(notifications: Int)

    /// The kind alone, for the log.
    var logLabel: String {
        switch self {
        case .noAccount: "no account"
        case .ledgerUnwritable: "ledger unwritable"
        case .noInformation: "no information"
        case .checked: "checked"
        }
    }
}
