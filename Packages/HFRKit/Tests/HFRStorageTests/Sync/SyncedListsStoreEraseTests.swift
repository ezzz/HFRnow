// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRStorage

/// #1595: an erased account or a forgotten reading position does not come back from the cloud copy, and a removed
/// account's cloud keys can be erased.
extension SyncedListsStoreTests {
    @Test func eraseRemovesTheAccountsCloudKeysBeforeItsLocalRecordsAndNothingComesBack() async throws {
        let fixture = await Self.make()
        try await fixture.positions.advance(Self.topic, to: Self.position(page: 2, at: 0), account: "Alice")
        try await fixture.superFavorites.add(Self.topic, account: "Alice", at: Self.start)
        await fixture.sync.handle(.listsChanged)
        await fixture.sync.handle(.flushPositions)
        #expect(fixture.cloudPositions()?.count == 1)
        #expect(fixture.cloudSuperFavorites() != nil)

        #expect(await fixture.sync.eraseAccount("Alice"))
        #expect(fixture.cloud.value(forKey: Self.positionsKey) == nil)
        #expect(fixture.cloud.value(forKey: Self.superKey) == nil)
        #expect(await fixture.positions.records(for: "Alice").isEmpty)
        #expect(await fixture.superFavorites.favorites(for: "Alice").isEmpty)

        await fixture.sync.handle(.positionsChanged)
        await fixture.sync.handle(.flushPositions)
        await fixture.sync.handle(.listsChanged)
        await fixture.receive([Self.positionsKey: nil, Self.superKey: nil])
        let relaunched = await fixture.relaunched()
        await relaunched.handle(.flushPositions)
        #expect(await fixture.positions.records(for: "Alice").isEmpty, "the cloud copy brought the positions back")
        #expect(await fixture.superFavorites.favorites(for: "Alice").isEmpty)
        #expect(fixture.cloudPositions() == nil)
        #expect(fixture.cloudSuperFavorites() == nil)
    }

    @Test func aForgottenPositionIsNotUndoneByTheNextPushNorByTheCloud() async throws {
        let fixture = await Self.make()
        try await fixture.positions.advance(Self.topic, to: Self.position(page: 2, at: 0), account: "Alice")
        try await fixture.positions.advance(Self.other, to: Self.position(page: 3, at: 1), account: "Alice")
        await fixture.sync.handle(.flushPositions)
        #expect(fixture.cloudPositions()?.count == 2)

        try await fixture.positions.remove(Self.topic, account: "Alice", now: Self.start.addingTimeInterval(10))
        await fixture.sync.handle(.positionsChanged)
        await fixture.sync.handle(.flushPositions)

        #expect(await fixture.positions.records(for: "Alice").map(\.topic) == [Self.other])
        #expect(fixture.cloudPositions()?.map(\.topic) == [Self.other])
        // The cloud's older record, replayed by a server change, stays out; a newer reading elsewhere comes back.
        let replayed = ReadingPositionRecord(topic: Self.topic, position: Self.position(page: 2, at: 0))
        await fixture.receive([Self.positionsKey: Self.envelope([replayed])])
        #expect(await fixture.positions.position(of: Self.topic, account: "Alice") == nil)
        let newer = ReadingPositionRecord(topic: Self.topic, position: Self.position(page: 5, at: 20))
        await fixture.receive([Self.positionsKey: Self.envelope([newer])])
        #expect(await fixture.positions.position(of: Self.topic, account: "Alice")?.page == 5)
    }

    @Test func anAccountThatLeftTheAppHasItsCloudKeysAndListsErased() async throws {
        let fixture = await Self.make()
        try await fixture.superFavorites.add(Self.topic, account: "Alice", at: Self.start)
        let smiley = try #require(URL(string: "https://forum-images.hardware.fr/images/perso/fake.gif"))
        try await fixture.smileyFavorites.add(code: "[:fake]", url: smiley, account: "Alice")
        await fixture.sync.handle(.listsChanged)
        #expect(fixture.cloudSuperFavorites() == [Self.favorite()])
        // The app no longer lists the account (it was removed).
        let removed = SyncedListsStore(
            cloud: fixture.cloud, pseudoLists: fixture.pseudoLists, superFavorites: fixture.superFavorites,
            smileyFavorites: fixture.smileyFavorites, positions: fixture.positions, deviceState: fixture.deviceState,
            accounts: { [] }, clock: { fixture.clock.now }, sleep: { _ in }
        )
        await removed.start()

        #expect(await removed.eraseAccount("Alice"))
        await removed.handle(.listsChanged)

        #expect(fixture.cloud.value(forKey: Self.superKey) == nil)
        #expect(fixture.cloud.value(forKey: Self.smileyKey) == nil)
        #expect(await fixture.superFavorites.favorites(for: "Alice").isEmpty)
        #expect(await fixture.smileyFavorites.favorites(for: "Alice").isEmpty)
    }

    @Test func eraseLeavesTheOtherAccountsAndTheOtherAppleIDsQuarantineAlone() async throws {
        let bobKey = "superfavorites.bob"
        let held = SyncedListsDeviceState(
            owner: "apple-1",
            quarantine: [
                "apple-1": SyncQuarantineEntry(savedAt: Self.start, values: [
                    Self.superKey: Self.envelope([Self.favorite()]), "digest.\(Self.superKey)": .string("d"),
                    bobKey: Self.envelope([Self.favorite(Self.other)])
                ]),
                "apple-2": SyncQuarantineEntry(savedAt: Self.start, values: [Self.superKey: Self.envelope([Self.favorite()])])
            ]
        )
        let fixture = await Self.make(cloud: [bobKey: Self.envelope([Self.favorite(Self.other)])], deviceState: held)

        #expect(await fixture.sync.eraseAccount("Alice"))

        #expect(fixture.cloud.value(forKey: bobKey) != nil)
        #expect(Set(fixture.quarantine()["apple-1"]?.values.keys.map { $0 } ?? []) == [bobKey])
        #expect(fixture.quarantine()["apple-2"]?.values.keys.map { $0 } == [Self.superKey])
    }

    @Test func anEraseMadeWhileSignedOutRemovesTheCloudKeysWhenTheAppleIDIsBack() async throws {
        let fixture = await Self.make(cloud: [Self.superKey: Self.envelope([Self.favorite()])])
        try await fixture.superFavorites.add(Self.topic, account: "Alice", at: Self.start)
        await fixture.switchAppleID(to: nil)

        #expect(await fixture.sync.eraseAccount("Alice") == false)
        #expect(await fixture.superFavorites.favorites(for: "Alice").isEmpty)

        await fixture.switchAppleID(to: "apple-1", values: [Self.superKey: Self.envelope([Self.favorite()])])
        #expect(fixture.cloud.value(forKey: Self.superKey) == nil)
        #expect(await fixture.superFavorites.favorites(for: "Alice").isEmpty, "the cloud's list came back over the erase")
        #expect(fixture.deviceState.saved?.erasures.isEmpty == true)
    }
}
