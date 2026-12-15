@testable import SwiftHFR
import Testing

/// #693: the one rule every screen without content follows (the lists, the profile, the reader).
struct ScreenLoadStateTests {
    @Test func aRetryClearsTheFailureWhileItRuns() {
        // `ContentLoader` keeps the error until a load succeeds; legacy clears it when a load starts (#1309).
        #expect(ScreenLoadState(error: .offline, isLoading: true) == .loading)
        #expect(ScreenLoadState(error: .offline, isLoading: false) == .failed(.offline))
    }

    @Test func aRunningLoadShowsTheSpinner() {
        #expect(ScreenLoadState(error: nil, isLoading: true) == .loading)
    }

    @Test func aListThatIsNotLoadingShowsNothing() {
        #expect(ScreenLoadState(error: nil, isLoading: false) == .idle)
    }

    @Test func aTimeOutIsAFailureLikeAnyOther() {
        #expect(ScreenLoadState(error: .timedOut, isLoading: false) == .failed(.timedOut))
    }
}
