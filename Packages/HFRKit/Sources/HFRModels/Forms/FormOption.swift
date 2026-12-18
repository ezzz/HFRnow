// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// An `<option>` of a form `<select>`.
public struct FormOption: Sendable, Hashable, Codable {
    /// The `value` attribute.
    public var value: String
    /// Visible label, entity-decoded.
    public var label: String

    /// Creates an option.
    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}
