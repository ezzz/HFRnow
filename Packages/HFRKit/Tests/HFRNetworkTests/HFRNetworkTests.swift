// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Testing
@testable import HFRNetwork

@Test func moduleIsLinked() {
    #expect(HFRNetwork.moduleName == "HFRNetwork")
}
