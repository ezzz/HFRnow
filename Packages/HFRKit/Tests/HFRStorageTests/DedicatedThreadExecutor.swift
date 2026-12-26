// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// A task executor with a thread of its own, for a test whose double must block (a synchronous persistence held until the
/// test acts, #1140). Under `withTaskExecutorPreference(_:)` or `Task(executorPreference:)`, the task's nonisolated code and
/// the jobs of the default actors it calls run here (SE-0417), so a blocking wait holds this thread, never one of the shared
/// cooperative pool that the other tests, and the work the test waits for, need. One executor per test: a blocked thread
/// runs nothing else. `stop()` ends the thread once the jobs it was given have run; later jobs go to the shared pool.
final class DedicatedThreadExecutor: TaskExecutor, @unchecked Sendable {
    // `jobs` and `stopped` are guarded by `condition`.
    private let condition = NSCondition()
    private var jobs: [UnownedJob] = []
    private var stopped = false
    // Set once, before the thread starts.
    private var thread: Thread?

    init(name: String) {
        let thread = Thread { [self] in loop() }
        thread.name = name
        self.thread = thread
        thread.start()
    }

    /// Whether the caller runs on this executor's thread: a blocking double checks it before it waits.
    var isCurrent: Bool { Thread.current === thread }

    /// After `stop()` the thread may be gone: a job that comes then runs on the shared pool rather than never.
    func enqueue(_ job: consuming ExecutorJob) {
        condition.lock()
        if stopped {
            condition.unlock()
            globalConcurrentExecutor.enqueue(job)
            return
        }
        jobs.append(UnownedJob(job))
        condition.signal()
        condition.unlock()
    }

    func stop() {
        condition.lock()
        stopped = true
        condition.signal()
        condition.unlock()
    }

    private func loop() {
        while true {
            condition.lock()
            while jobs.isEmpty, !stopped { condition.wait() }
            if jobs.isEmpty {
                condition.unlock()
                return
            }
            let job = jobs.removeFirst()
            condition.unlock()
            job.runSynchronously(on: asUnownedTaskExecutor())
        }
    }
}
