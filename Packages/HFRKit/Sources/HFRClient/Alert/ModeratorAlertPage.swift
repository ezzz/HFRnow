// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// What HFR serves at a message's alert link.
public enum ModeratorAlertPage: Sendable {
    /// HFR says the message was already reported: a `.hop` with a link or an input instead of the form (legacy rule,
    /// `AlerteModoViewController.m:154-160`, LOT-037 `.alertPrepare`). `message` is HFR's own sentence, never a fixed
    /// text (`R88`).
    case alreadyAlerted(message: String?)
    /// The alert form (`R46`), ready for `ModeratorAlertFlow.submit`.
    case form(ModeratorAlertForm)
}
