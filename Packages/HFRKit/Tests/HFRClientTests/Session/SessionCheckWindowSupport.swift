// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
@testable import HFRNetwork
@testable import HFRClient

/// A monotonic clock the test moves (#1424).
final class WindowTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var instant = ContinuousClock.now

    /// The current instant.
    var now: ContinuousClock.Instant {
        lock.lock()
        defer { lock.unlock() }
        return instant
    }

    /// Moves the clock by `seconds` (back when negative).
    func advance(by seconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        instant = instant.advanced(by: .seconds(seconds))
    }
}

/// Accounts, probe answers and refresh flows of the #1424 window tests. Cookie values are fake.
struct WindowFixture {
    let start = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
    let clock = WindowTestClock()

    func cookie(_ name: String, _ value: String) -> StoredCookie {
        StoredCookie(name: name, value: value, domain: ".hardware.fr", path: "/", expiresDate: start.addingTimeInterval(86_400))
    }

    func identity(_ user: String) -> [StoredCookie] {
        [cookie("md_user", user), cookie("md_passs", "pass")]
    }

    /// An account session that may only contact the loopback host: a write that leaves the gate fails before the network.
    func account(_ user: String = "user2") -> HFRSession {
        HFRSession(
            cookies: identity(user), hashCheck: "fake-token", now: start, configuration: .ephemeral,
            hosts: .exactHost("127.0.0.1")
        )
    }

    /// A probe answer: the profile page (`R55-p1`, which sets `md_user` again) or the login form (`W00`).
    func step(
        profilePage: Bool = true, user: String = "user2", during: (@Sendable () async -> Void)? = nil
    ) throws -> ScriptedProbe.Step {
        let reply = try Capture.response(profilePage ? "R55-p1-profile-edit-page1" : "W00-login-form-anon")
        return ScriptedProbe.Step(reply: .success(reply), setCookies: [cookie("md_user", user)], during: during)
    }

    /// The real refresh flow on this fixture's clock, its probes made by `factory`.
    func refresh(_ factory: ProbeFactory) -> SessionRefreshFlow {
        let clock = clock
        return SessionRefreshFlow(clock: { clock.now }, makeProbe: { cookies, now in factory.make(cookies: cookies, now: now) })
    }
}
