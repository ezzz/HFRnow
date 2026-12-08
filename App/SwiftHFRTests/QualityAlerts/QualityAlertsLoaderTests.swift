import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import Testing

/// The Alertes Qualitay list through the shared `ContentLoader` rules (#1553): stopping, dismissing, retrying, failures.
@MainActor
struct QualityAlertsLoaderTests {
    typealias Support = QualityAlertsTestSupport

    /// A tab or a window going away stops the load (`suspendLoad`, #1404); a visit's task being cancelled does not: the loader
    /// finishes a pull that was dismissed (#1553).
    @Test func aStoppedFirstLoadIsNeitherAFailureNorAnEmptyList() async throws {
        let items = try Support.capturedItems()
        let store = InMemorySettingsStore()
        let entered = AQGate()
        let release = AQGate()
        let source = FakeQualityAlertsSource { (call: Int) async throws(AQError) -> [AQFeedItem] in
            if call == 0 {
                await entered.open()
                await release.wait()
                throw .network(.cancelled)
            }
            return items
        }
        let model = Support.model(source: source, store: store)
        let visit = Task { await model.load() }
        await entered.wait()
        #expect(model.suspendLoad())
        await release.open()
        await visit.value
        #expect(source.calls == 1) // a cancellation that was asked for is not asked again
        // Nothing was learned, so the screen still shows its spinner state and nothing is marked seen.
        #expect(!model.hasLoaded && !model.isLoading && model.loader.wasSuspended)
        #expect(model.failure == nil && model.rows.isEmpty)
        #expect(store.value(for: SettingKey.aqLastCheck) == nil)
        // Asking again works.
        await model.load()
        #expect(model.hasLoaded && model.rows.count == 25)
    }

    @Test func aDismissedPullDoesNotDropTheLoad() async throws {
        let items = try Support.capturedItems()
        let store = InMemorySettingsStore()
        let entered = AQGate()
        let release = AQGate()
        // As the real transport: a request whose task was cancelled answers `.cancelled`.
        let source = FakeQualityAlertsSource { _ async throws(AQError) -> [AQFeedItem] in
            await entered.open()
            await release.wait()
            if Task.isCancelled { throw .network(.cancelled) }
            return items
        }
        let model = Support.model(source: source, store: store)
        let pull = Task { await model.load() }
        await entered.wait()
        pull.cancel()
        await release.open()
        await pull.value
        // The loader's own task was not cancelled: the load finished and marked the list seen.
        #expect(model.rows.count == 25 && model.failure == nil)
        #expect(store.value(for: SettingKey.aqLastCheck) == Support.shownAt)
    }

    /// The retry banner of every list: the rows stay and the failure is the shared `ListLoadError`, so `LoadFailureBanner` has
    /// a title, a detail and « Réessayer » to show (#1553).
    @Test func aFailedRefreshWithRowsShowsTheRetryBanner() async throws {
        let items = try Support.capturedItems()
        let source = FakeQualityAlertsSource { (call: Int) async throws(AQError) -> [AQFeedItem] in
            if call == 0 { return items }
            throw .network(.offline)
        }
        let model = Support.model(source: source)
        await model.load()
        await model.load()
        #expect(model.rows.count == 25)
        let failure = try #require(model.failure)
        #expect(failure == .offline)
        #expect(failure.action(canRelogin: false) == .retry)
        #expect(!failure.title.isEmpty && !failure.detail.isEmpty)
    }

    @Test func theServiceTimeoutNamesTheServiceNotTheForum() {
        let failure = ListLoadError(AQError.network(.timedOut))
        #expect(failure.title == "Le service ne répond pas")
        #expect(failure.detail == "Le service des Alertes Qualitay n'a pas répondu à temps. Réessaie dans un moment.")
        #expect(ListLoadError(AQError.http(statusCode: 503)) == .other)
        // Not `.server` (« Erreur du forum »): the service is not the forum.
        #expect(ListLoadError(AQError.network(.httpStatus(code: 503, url: URL(filePath: "/")))) == .other)
        #expect(ListLoadError(AQError.network(.offline)) == .offline)
    }

    /// One screen asks once (the model is shared with the badge); a load stopped by the window going away is asked again.
    @Test func aVisitAsksOncePerScreenAndRetriesWhatWasStopped() async throws {
        let items = try Support.capturedItems()
        let entered = AQGate()
        let release = AQGate()
        let source = FakeQualityAlertsSource { (call: Int) async throws(AQError) -> [AQFeedItem] in
            if call == 0 {
                await entered.open()
                await release.wait()
                throw .network(.cancelled)
            }
            return items
        }
        let visit = QualityAlertsVisit(model: Support.model(source: source))
        let first = Task { await visit.onAppear() }
        await entered.wait()
        #expect(visit.suspendLoad())
        await release.open()
        await first.value
        #expect(visit.hasSuspendedLoad && source.calls == 1)
        await visit.onAppear() // the screen's one request was made: nothing more
        #expect(source.calls == 1)
        await visit.retry()
        #expect(source.calls == 2 && !visit.hasSuspendedLoad)
    }
}
