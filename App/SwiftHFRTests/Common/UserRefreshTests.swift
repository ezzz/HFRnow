import HFRStorage
@testable import SwiftHFR
import Testing

/// The two haptics of a refresh the user asked for (#1790, legacy `AppHaptics.refreshStarted` / `refreshCompleted`).
@MainActor
struct UserRefreshTests {
    private final class Recorder {
        var played: [HapticFeedback.Kind] = []
    }

    private func make(_ recorder: Recorder, _ settings: [String: SettingRawValue] = [:]) -> HapticFeedback {
        HapticFeedback(store: InMemorySettingsStore(settings)) { recorder.played.append($0) }
    }

    @Test func aSuccessfulRefreshPlaysTheStartAndTheCompletionHaptic() async {
        let recorder = Recorder()
        let succeeded = await UserRefresh.run(haptics: make(recorder)) { true }
        #expect(succeeded)
        #expect(recorder.played == [.impact(.light), .impact(.light)])
    }

    @Test func aFailedRefreshPlaysTheStartHapticOnly() async {
        let recorder = Recorder()
        let succeeded = await UserRefresh.run(haptics: make(recorder)) { false }
        #expect(!succeeded)
        #expect(recorder.played == [.impact(.light)])
    }

    @Test func aPullPlaysTheCompletionHapticOnly() async {
        let recorder = Recorder()
        await UserRefresh.run(haptics: make(recorder), startsWithHaptic: false) { true }
        #expect(recorder.played == [.impact(.light)])
    }

    @Test func theSettingOffSilencesBothAndKeepsTheRefresh() async {
        let recorder = Recorder()
        var ran = false
        await UserRefresh.run(haptics: make(recorder, ["haptics": .bool(false)])) {
            ran = true
            return true
        }
        #expect(ran)
        #expect(recorder.played.isEmpty)
    }

    @Test func aLoaderRefreshSucceedsWhenItTookAValue() async {
        let recorder = Recorder()
        let loader = ContentLoader<Int>()
        await UserRefresh.run(loader, haptics: make(recorder)) { await loader.load { () async throws(ListLoadError) -> Int in 1 } }
        #expect(recorder.played == [.impact(.light), .impact(.light)])
    }

    @Test func aLoaderRefreshThatFailedPlaysNoCompletion() async {
        let recorder = Recorder()
        let loader = ContentLoader<Int>()
        await loader.load { () async throws(ListLoadError) -> Int in 1 }
        await UserRefresh.run(loader, haptics: make(recorder)) {
            await loader.load { () async throws(ListLoadError) -> Int in throw .offline }
        }
        // The rows stay (a failed reload keeps them) but nothing was updated.
        #expect(loader.value == 1)
        #expect(recorder.played == [.impact(.light)])
    }

    @Test func aCancelledLoadPlaysNoCompletion() async {
        let recorder = Recorder()
        let loader = ContentLoader<Int>()
        await UserRefresh.run(loader, haptics: make(recorder)) {
            let load = Task {
                await loader.load { () async throws(ListLoadError) -> Int in
                    do { try await Task.sleep(for: .seconds(30)) } catch { throw .cancelled }
                    return 1
                }
            }
            while !loader.isLoading { await Task.yield() }
            loader.cancel()
            _ = await load.value
        }
        #expect(recorder.played == [.impact(.light)])
    }

    /// A load stopped by the loader (`suspend()` on a scene change) plays no completion even with `completesOnFailure`: legacy
    /// drops it silently (`MainWindow.swift:82`, `:85-88`; `MPListView.swift:276-284` @ 87fe0d1c).
    @Test func aLoadTheLoaderDroppedPlaysNoCompletionEvenWithCompletesOnFailure() async {
        let recorder = Recorder()
        let loader = ContentLoader<Int>()
        await UserRefresh.run(loader, haptics: make(recorder), completesOnFailure: true) {
            let load = Task {
                await loader.load { () async throws(ListLoadError) -> Int in
                    do { try await Task.sleep(for: .seconds(30)) } catch { throw .cancelled }
                    return 1
                }
            }
            while !loader.isLoading { await Task.yield() }
            _ = loader.suspend()
            _ = await load.value
        }
        #expect(recorder.played == [.impact(.light)])
    }

    @Test func aFailureTheLoaderAppliedPlaysTheCompletionWithCompletesOnFailure() async {
        let recorder = Recorder()
        let loader = ContentLoader<Int>()
        await UserRefresh.run(loader, haptics: make(recorder), completesOnFailure: true) {
            await loader.load { () async throws(ListLoadError) -> Int in throw .offline }
        }
        #expect(recorder.played == [.impact(.light), .impact(.light)])
    }

    /// A page applied and then a failure inside one refresh (the topic list's filter re-ask): the list shows the failure, so no
    /// completion.
    @Test func anAppliedLoadFollowedByAFailureInTheSameRefreshPlaysNoCompletion() async {
        let recorder = Recorder()
        let loader = ContentLoader<Int>()
        await UserRefresh.run(loader, haptics: make(recorder)) {
            await loader.load { () async throws(ListLoadError) -> Int in 1 }
            await loader.load { () async throws(ListLoadError) -> Int in throw .offline }
        }
        #expect(recorder.played == [.impact(.light)])
    }
}
