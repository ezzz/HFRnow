// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import SwiftSoup

/// Entry point from an HTML string to the backend's document. Internal: SwiftSoup never leaves HFRParsing (ADR 0002).
enum HTMLDocumentLoader {
    /// Counts the full-page parses made inside `$parseCounter`'s scope (tests, #1733): the work done, not the time it took.
    final class ParseCounter: @unchecked Sendable {
        /// Only read and written by the one task that runs inside the scope.
        private(set) var count = 0
        func record() { count += 1 }
    }

    /// Set by a test around the call it measures; nil in the app, where `document(from:)` only pays a task-local read.
    @TaskLocal static var parseCounter: ParseCounter?

    /// Parses a full page; backend failures become `ParsingError.malformedDocument`.
    static func document(from html: String) throws(ParsingError) -> Document {
        parseCounter?.record()
        do {
            // `SwiftSoup.parse` switches to the XML parser on a leading `<?xml`; HFR pages always need HTML rules.
            return try SwiftSoup.parseHTML(html)
        } catch {
            throw .malformedDocument
        }
    }
}
