// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// The one reading of a query parameter that must appear exactly once (#1552).
public enum QueryParameter {
    /// The value of the parameter `name` when it appears exactly once in `items`: a repeated one is ambiguous, the server may
    /// read either copy. Nil when absent or repeated; a parameter without a value reads as nil too.
    public static func single(_ name: String, in items: [URLQueryItem]) -> String? {
        let values = items.filter { $0.name == name }
        guard values.count == 1 else { return nil }
        return values[0].value
    }
}
