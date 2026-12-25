// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// Which transport a fetch goes through.
public enum FetchIdentity: Sendable, Equatable {
    /// Cookie-less: never marks anything read (HFR-PROTOCOL §7, E25). Default for topic pages.
    case anonymous
    /// The account's session: needed for personal lists, flags and reading as the user.
    case authenticated
}
