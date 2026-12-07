import UIKit

/// When the reader is on screen (issue #750): SwiftUI's `onAppear` and `onDisappear`, checked against the web view's window.
extension ReaderWebController {
    /// The screen is back: `show` loads again (call it before `show`).
    func resume() {
        stopped = false
        stoppedDocument = nil
    }

    /// SwiftUI's `onAppear`: the screen is back (`resume()`).
    func viewAppeared() {
        disappeared = false
        pendingLeave?.cancel()
        pendingLeave = nil
        resume()
    }

    /// SwiftUI's `onDisappear`. SwiftUI also sends it to a reader pushed again in a collapsed split view, in the same
    /// millisecond as its `onAppear` and before its web view is in a window, and then never sends `onAppear` again although
    /// the reader stays on screen (issue #750: every topic opened after the first one, #643 on conversations). So the
    /// window decides: the reader leaves (`events.left`) only when its web view is in none, and one stopped while it was
    /// on its way in comes back when its web view enters a window (`windowDidChange`).
    func viewDisappeared() {
        disappeared = true
        guard webView.window == nil else {
            ReaderLog.debug("disappear ignored: in a window")
            return
        }
        guard hasBeenInWindow else { return leaveUnlessItsWindowComes() }
        events.left()
    }

    /// A reader whose web view never was in a window is on its way in (the push above): leaving now cancels its first load,
    /// and the window then restarts it (#1590: two loads per open, the first cut, and a page loaded into a web view that
    /// had just left and entered). It leaves for good only if no window comes within `leaveGrace`; a window that comes later
    /// still brings it back (`windowDidChange`).
    private func leaveUnlessItsWindowComes() {
        pendingLeave?.cancel()
        // The leave is held by the task, not read through `self`: a reader popped before its window may free the controller
        // inside the grace, and the model must still hear it left (its load and wait watch stop).
        let left = events.left
        pendingLeave = Task { [weak self, leaveGrace] in
            try? await Task.sleep(for: leaveGrace)
            guard !Task.isCancelled else { return }
            if let self, !(disappeared && webView.window == nil) { return }
            ReaderLog.debug("disappear confirmed: no window within the grace")
            left()
        }
    }

    /// UIKit's ground truth for "on screen" (the web view's `didMoveToWindow`): a stopped reader whose web view enters a
    /// window is on screen again, and one SwiftUI said had gone leaves once its web view leaves the window (issue #750).
    func windowDidChange(inWindow: Bool) {
        ReaderLog.debug("window in=\(inWindow) token=\(document?.token ?? -1) stopped=\(stopped) disappeared=\(disappeared)")
        if inWindow {
            hasBeenInWindow = true
            let deferred = pendingLeave != nil
            pendingLeave?.cancel()
            pendingLeave = nil
            guard stopped else {
                // The `.task` SwiftUI cancelled with that disappearance may have skipped the load (`onAppear` checks
                // `Task.isCancelled`): the model starts it again, as for a reader that left (it never loads twice).
                if deferred { events.returned() }
                return
            }
            let document = stoppedDocument
            resume()
            show(document)
            events.returned()
        } else if disappeared, !stopped {
            events.left()
        }
    }
}
