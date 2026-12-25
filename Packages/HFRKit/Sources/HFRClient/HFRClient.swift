// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import HFRModels
import HFRNetwork
import HFRParsing

/// Namespace marker for the HFRClient module.
/// Multi-step forum flows (fetch → parse → submit → classify) composed from HFRNetwork and HFRParsing (ADR 0008).
public enum HFRClient {
    public static let moduleName = "HFRClient"
}
