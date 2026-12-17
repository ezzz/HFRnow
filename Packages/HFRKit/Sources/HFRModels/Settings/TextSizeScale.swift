// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// The `text_size_scale` setting, a percentage.
public enum TextSizeScale: Int, Sendable, Codable, CaseIterable {
    /// 100 % (default).
    case percent100 = 100
    /// 110 %.
    case percent110 = 110
    /// 120 %.
    case percent120 = 120
    /// 130 %.
    case percent130 = 130
}
