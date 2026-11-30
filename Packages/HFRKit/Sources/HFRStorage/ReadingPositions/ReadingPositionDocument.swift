import Foundation

/// Everything the reading-position store persists, in one file so a save is atomic across accounts.
public struct ReadingPositionDocument: SmallStoreDocument {
    /// Format version written by this code. A larger version on disk is never overwritten (see `ReadingPositionStore`).
    public static let currentVersion = 1

    /// A document without any position.
    public static var empty: Self { Self() }
    /// Dates as seconds since 1970, a plain JSON number: the same on Darwin and Linux; keys sorted.
    public static var fileFormat: SmallStoreFileFormat {
        SmallStoreFileFormat(
            encoder: {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                encoder.dateEncodingStrategy = .secondsSince1970
                return encoder
            },
            decoder: {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .secondsSince1970
                return decoder
            }
        )
    }

    /// Format version.
    public var version: Int
    /// Records keyed by the account key (`AccountKey`), one per topic, in no particular order. Files written before #1184
    /// may hold other spellings of a key: the store merges them on read.
    public var accounts: [String: [ReadingPositionRecord]]

    /// Creates a document.
    public init(version: Int = ReadingPositionDocument.currentVersion, accounts: [String: [ReadingPositionRecord]] = [:]) {
        self.version = version
        self.accounts = accounts
    }
}
