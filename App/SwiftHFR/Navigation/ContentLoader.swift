import Foundation
import Observation

/// Loads one value with the rules every list screen shares: one load at a time, the content stays while a reload runs
/// or fails, and a superseded load can never overwrite a newer one (LOTS "Issues to open" #6 and #7).
@MainActor
@Observable
final class ContentLoader<Value: Sendable> {
    /// The last value loaded successfully; kept while reloading and after a failed reload.
    private(set) var value: Value?
    /// A load is running.
    private(set) var isLoading = false
    /// Failure of the latest load; cleared by the next success.
    private(set) var error: ListLoadError?
    /// The last load was stopped by `suspend()` (its window went away, #1404) and nothing loaded since: the list asks for it
    /// again on return. Kept here, with the list's model, so a screen rebuilt meanwhile (a root swap) still knows.
    private(set) var wasSuspended = false
    /// Changes with every value set, so a view of `value` can keep what it derived from it until the next one (#1510). Not
    /// observed: who reads it reads `value` too.
    @ObservationIgnored private(set) var valueVersion = 0
    /// When `value` was set: the rows' relative dates (« il y a 3 min ») are drawn against it, so a reload of the same content
    /// draws them again (#1510).
    private(set) var loadedAt = Date.distantPast
    /// The clock `loadedAt` reads; a test sets it.
    @ObservationIgnored var clock: @MainActor () -> Date = { .now }

    /// How many results `finish` applied (a value or a failure; a cancelled or superseded load applies none).
    @ObservationIgnored private var appliedCount = 0

    private var generation = 0
    private var task: Task<Bool, Never>?

    /// Runs `operation` as the current load, superseding any load in flight, and returns when it has been applied or dropped:
    /// true only when this call's value is now `value` (a superseded or failed load returns false).
    ///
    /// The work runs in its own task so that cancelling the caller (a pull-to-refresh that is dismissed) does not leave the
    /// screen in a half-loaded state; only a newer `load` or `cancel()` supersedes it. A `.cancelled` that neither asked for is
    /// retried once when `retriesUnrequestedCancellation` (an operation that only reads), then shown as `.other` (#1191).
    @discardableResult
    func load(
        retriesUnrequestedCancellation: Bool = true, _ operation: @escaping @Sendable () async throws(ListLoadError) -> Value
    ) async -> Bool {
        task?.cancel()
        generation += 1
        wasSuspended = false
        let mine = generation
        isLoading = true
        let task = Task { [weak self] in
            let result: Result<Value, ListLoadError>
            do throws(ListLoadError) {
                // A cancellation nobody asked for is asked once more (`cancel()` and a newer load cancel this task; #1191).
                if retriesUnrequestedCancellation {
                    result = .success(try await retryingUnrequestedCancellation(cancelledAs: .cancelled, operation))
                } else {
                    result = .success(try await operation())
                }
            } catch {
                result = .failure(error)
            }
            return self?.finish(result, generation: mine) ?? false
        }
        self.task = task
        return await task.value
    }

    /// Returns once no load is running: the one in flight, or the one that superseded it, was applied, failed or was stopped.
    func loadInFlight() async {
        while isLoading, let task { _ = await task.value }
    }

    /// Runs `refresh` and says whether this loader took a new value meanwhile and holds no failure: false for a failed or
    /// cancelled load (#1790, the completion haptic of a refresh the user asked for). A newer load that applies meanwhile counts:
    /// the list was updated all the same.
    func didUpdate(during refresh: () async -> Void) async -> Bool {
        await outcome(during: refresh) == .updated
    }

    /// What `refresh` did to this loader: it took a new value and holds no failure (`updated`), it ended on a failure the loader
    /// applied (`failed`), or nothing was applied: cancelled by `cancel()` / `suspend()` or superseded (`dropped`).
    func outcome(during refresh: () async -> Void) async -> RefreshOutcome {
        let version = valueVersion
        let applied = appliedCount
        await refresh()
        if valueVersion != version && error == nil { return .updated }
        if appliedCount != applied && error != nil { return .failed }
        return .dropped
    }

    /// Stops the load in flight without changing the content.
    func cancel() {
        task?.cancel()
        task = nil
        generation += 1
        isLoading = false
    }

    /// Stops the load in flight as `cancel()` does and remembers it (`wasSuspended`); true when there was one.
    func suspend() -> Bool {
        guard isLoading else { return false }
        cancel()
        wasSuspended = true
        return true
    }

    /// Forgets the last failure and keeps the value: a new query starts over the previous one's rows (#2037).
    func forgetError() { error = nil }

    /// Forgets the value and keeps the failure: a new query that failed must not leave the previous one's rows.
    func forgetValue() {
        value = nil
        valueVersion += 1
    }

    /// Stops the load in flight and forgets the value and the failure.
    func reset() {
        cancel()
        value = nil
        valueVersion += 1
        error = nil
    }

    /// Applies `result` unless a newer load superseded it; true when it applied a value.
    private func finish(_ result: Result<Value, ListLoadError>, generation mine: Int) -> Bool {
        // A superseded load is dropped whatever it carries.
        guard mine == generation else { return false }
        appliedCount += 1
        isLoading = false
        switch result {
        case .success(let loaded):
            value = loaded
            valueVersion += 1
            loadedAt = clock()
            error = nil
            return true
        case .failure(.cancelled):
            // `cancel()` and a newer load change the generation, so this one was not asked for and came twice: a failure,
            // never a screen left with no value, no load and no error (#1191, the reader's rule of #566).
            error = .other
            return false
        case .failure(let failure):
            error = failure
            return false
        }
    }
}
