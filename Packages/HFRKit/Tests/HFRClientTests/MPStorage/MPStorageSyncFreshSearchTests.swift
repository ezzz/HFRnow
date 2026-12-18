// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRClient

/// When `create` may skip the MP-list search before its POST (#1395): only right after this loop's own `.notFound`, and
/// never after a later detect or creation that did not end the same way.
struct MPStorageSyncFreshSearchTests {
    typealias Fixture = MPStorageSyncFixture

    @Test("#1395: a later failed detect forgets the fresh not-found search")
    func aFailedDetectResetsTheFreshSearch() async throws {
        let remote = ScriptedMPStorageRemote(
            finds: [.success(nil), .failure(.network(.offline))],
            creations: [.success(.created(try Fixture.snapshot(post: 42)))]
        )
        let (sync, _) = MPStorageSyncTests.make(remote: remote)
        #expect(try await sync.detect(now: Fixture.now) == .notFound)
        await #expect(throws: MPStorageSyncError.transport(.network(.offline))) {
            try await sync.detect(now: Fixture.now.addingTimeInterval(10))
        }
        try await sync.create(now: Fixture.now.addingTimeInterval(20))
        #expect(await remote.calls == [.find, .find, .create])
    }

    @Test("#1395: a failed creation is retried with the search, its POST may have been stored")
    func aFailedCreationResetsTheFreshSearch() async throws {
        let remote = ScriptedMPStorageRemote(
            finds: [.success(nil)],
            creations: [.failure(.network(.offline)), .success(.created(try Fixture.snapshot(post: 42)))]
        )
        let (sync, _) = MPStorageSyncTests.make(remote: remote)
        #expect(try await sync.detect(now: Fixture.now) == .notFound)
        await #expect(throws: MPStorageSyncError.transport(.network(.offline))) {
            try await sync.create(now: Fixture.now.addingTimeInterval(5))
        }
        try await sync.create(now: Fixture.now.addingTimeInterval(10))
        #expect(await remote.calls == [.find, .createAfterFreshSearch, .create])
    }
}
