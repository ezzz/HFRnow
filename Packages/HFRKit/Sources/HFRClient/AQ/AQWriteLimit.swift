// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Synchronization

/// Keeps this device's AQ writes under the AQ service's anti-flood ban (#1066, HFR-PROTOCOL §8).
///
/// The server deletes every recent AQ of an address and blacklists it for good once 3 AQs from it are under 60 s old
/// (`addAlerte.php:68-90`, `T67`), and an addition can set the ban off too (#369). Behind a shared address (a mobile
/// carrier's NAT) every subscriber then loses the service. At most `maximumWrites` writes, creations and additions alike, in
/// any `window`, keeps this device one AQ short of the ban. A write counts when it is handed to the network, whatever its
/// answer: an unconfirmed one may have been recorded.
///
/// The window is longer than the server's: the client stamps a write when it leaves, the server dates it when it arrives,
/// up to `AQClient.createTimeout` later (a stalled write may land just before the next pair). The time is a
/// `ContinuousClock`'s: a clock change does not move it, and it keeps running while the device sleeps, as the server's does.
/// Not the system's uptime, an API that must be declared in the app's privacy manifest (#1119). The limit lives in memory:
/// an app killed and relaunched inside the window starts it again (HFR-PROTOCOL §8).
public final class AQWriteLimit: Sendable {
    /// Writes allowed in any `window`.
    public static let maximumWrites = 2
    /// Length of the window, in seconds: the server's 60 s (`addAlerte.php:68-69`), plus the create's timeout and slack.
    public static let window: Double = 90
    /// The device's limit: every `AQClient` shares it unless a test injects its own.
    public static let shared = AQWriteLimit()

    /// What the default clock counts from.
    private static let origin = ContinuousClock.now
    /// The default clock: seconds since `origin`.
    @Sendable static func deviceSeconds() -> Double { origin.duration(to: .now) / .seconds(1) }

    private let sent = Mutex<[Double]>([])
    private let now: @Sendable () -> Double

    /// Creates a limit on the device's `ContinuousClock`.
    public convenience init() {
        self.init(now: Self.deviceSeconds)
    }

    /// Creates a limit on another monotonic clock, `now` in seconds: an injection point for tests.
    public init(now: @escaping @Sendable () -> Double) {
        self.now = now
    }

    /// Records a write about to leave and returns nil, or, over the limit, returns the seconds until one is allowed and
    /// records nothing.
    func reserve() -> Double? {
        let instant = now()
        return sent.withLock { times -> Double? in
            times.removeAll { instant - $0 >= Self.window }
            if times.count >= Self.maximumWrites, let oldest = times.min() {
                return max(Self.window - (instant - oldest), 0)
            }
            times.append(instant)
            return nil
        }
    }
}
