// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// The `page` of `/user/editprofil.php` the app reads.
public enum EditProfilePage: Int, Sendable, CaseIterable {
    /// Page 1: read only to refresh the session cookies (`MultisManager.m:281`).
    case cookieRefresh = 1
    /// Page 5: carries `hash_check` and the avatar after a login (`IdentificationViewController.m:246`, `LoginService.swift:87-113`),
    /// and the row « Smilies persos » of the member's own created smileys (`R601a`).
    case hashAndAvatar = 5
}
