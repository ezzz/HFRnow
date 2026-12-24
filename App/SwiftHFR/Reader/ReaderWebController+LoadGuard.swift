import Foundation

// Port of HFRswift/Swift/MessagesView.swift (WebView.Coordinator `scheduleLoadGuards`, :1417-1440, `cancelPendingLoadTimers`, :1441-1446)
// @ 87fe0d1c. Differences: the load is not stopped after 10 s, so a page that comes late still shows and lands on its message.
/// The bound on a page the web view never says ready (#2030): without it « Chargement... » and the spinner beside the title could stay
/// for ever, the model's 10 s ending with the page's answer.
extension ReaderWebController {
    /// After this long the web view is shown as it is (legacy `documentReadyFallback`).
    static let revealLimit = Duration.seconds(5)
    /// After this long since the start of the load the spinner ends too (legacy `resourceTimeout`).
    static let loadLimit = Duration.seconds(10)

    /// Watches the load of `document` just started, in place of the previous one's watch.
    func startLoadGuard(for document: ReaderDocument) {
        loadGuard?.cancel()
        let clock = loadGuardClock
        let token = document.token
        loadGuard = Task { [weak self] in
            do {
                try await clock(Self.revealLimit)
                guard let self, !Task.isCancelled, self.document?.token == token else { return }
                ReaderLog.debug("no ready after \(Self.revealLimit) token=\(token): shown as it is")
                // To the model only: the page's own `ready`, if it still comes, lands on the message as usual.
                events.ready(token)
            } catch { return }
            do { try await clock(Self.loadLimit - Self.revealLimit) } catch { return }
            guard let self, !Task.isCancelled, self.document?.token == token else { return }
            events.loaded(token)
        }
    }

    /// The page is ready, stopped or failed: nothing to bound any more.
    func endLoadGuard() {
        loadGuard?.cancel()
        loadGuard = nil
    }
}
