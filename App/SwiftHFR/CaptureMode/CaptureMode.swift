#if DEBUG
import Foundation

/// The Debug capture mode (#1826): the app runs on anonymized local pages, with no network, so the App Store screenshots of #1381
/// show no real member, avatar or post and can be redone at every release.
///
/// Compiled in Debug builds only: this file, `CaptureTransport` and `CapturePages` are wrapped in `#if DEBUG`, and every use outside
/// `App/SwiftHFR/CaptureMode/` sits in an `#if DEBUG` block too (`CaptureModeSourceTests` holds both rules). A Release or Beta
/// build contains no code path to it.
enum CaptureMode {
    /// The launch argument that switches it on: `xcrun simctl launch <device> <bundle id> -captureMode`.
    static let argument = "-captureMode"
    /// The signed-in account of a capture, a fixture alias with no cookie, token or password behind it.
    static let accountName = "user1"

    /// Whether `arguments` ask for the capture mode.
    static func isRequested(arguments: [String]) -> Bool {
        arguments.contains(argument)
    }

    /// Whether this launch runs in capture mode.
    static let isActive = isRequested(arguments: ProcessInfo.processInfo.arguments)
}
#endif
