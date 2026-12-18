// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Testing
@testable import HFRModels

@Test func moduleIsLinked() {
    #expect(HFRModels.moduleName == "HFRModels")
}
