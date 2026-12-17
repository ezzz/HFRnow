// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// The one reading of a number in a link or a form field (#1552).
public enum PositiveInteger {
    /// `text` as an integer of at least 1 written with ASCII digits only (`Int("+5")` would accept a sign, and a Unicode digit
    /// is not a number HFR writes); nil otherwise, and when it overflows `Int`.
    public static func parse(_ text: some StringProtocol) -> Int? {
        guard !text.isEmpty, text.utf8.allSatisfy({ (48...57).contains($0) }), let value = Int(text), value > 0 else {
            return nil
        }
        return value
    }
}
