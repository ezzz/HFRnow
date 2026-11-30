import Foundation

/// Polls `condition` every `interval` until it holds or `timeout` has passed, and returns whether it held. The deadline
/// counts from the call (a `for _ in 0..<N` loop gives up after N sleeps, and on a loaded runner each sleep lasts longer
/// than asked, so a 1-5 s count budget turned slow runs red, #1331). A passing test returns as soon as its condition holds,
/// so only a real failure waits the whole deadline; the 60 s default is well above the slowest start seen on a loaded
/// simulator for a view that is not WebKit (the web suites use `ReaderWebTesting.until`, 240 s). The condition is read once
/// more at the deadline, so a state reached during the last sleep still counts.
@MainActor @discardableResult
func until(every interval: Duration = .milliseconds(20), timeout: Duration = .seconds(60), _ condition: () -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while !condition() {
        if clock.now > deadline || Task.isCancelled { return condition() }
        try? await Task.sleep(for: interval)
    }
    return true
}

/// `until` for a condition that has to `await` (an actor's state, a fake that records on its own queue).
@MainActor @discardableResult
func until(
    every interval: Duration = .milliseconds(20), timeout: Duration = .seconds(60), async condition: () async -> Bool
) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while await !condition() {
        if clock.now > deadline || Task.isCancelled { return await condition() }
        try? await Task.sleep(for: interval)
    }
    return true
}
