import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// #1531: « Se reconnecter » is offered to an account that lacks a live `md_id` (the profile needs it, #1420), not only to an
/// expired session. The rule is `StoredCookie.isLiveMemberID`, the one `UserProfileSource` uses. No request, test accounts only.
@MainActor
struct AccountReloginOfferTests {
    private static let memberID = StoredCookie(
        name: "md_id", value: "900001", domain: ".hardware.fr", expiresDate: Fake.tomorrow
    )
    private static let lapsedMemberID = StoredCookie(
        name: "md_id", value: "900001", domain: ".hardware.fr", expiresDate: Fake.now.addingTimeInterval(-60)
    )

    private func row(_ status: AccountSessionStatus, lacksMemberID: Bool) -> AccountRow {
        AccountRow(id: "user1", displayName: "User1", isMain: true, avatar: nil, status: status, lacksMemberID: lacksMemberID)
    }

    @Test func aHealthyAccountWithAMemberIDIsNeverOfferedIt() {
        for status in [AccountSessionStatus.restored, .checking, .valid] {
            #expect(!row(status, lacksMemberID: false).offersRelogin)
        }
    }

    @Test func anAccountWithoutALiveMemberIDIsOfferedItWhateverItsStatus() {
        for status in [AccountSessionStatus.restored, .checking, .valid, .expired] {
            #expect(row(status, lacksMemberID: true).offersRelogin)
        }
    }

    @Test func anExpiredSessionStillIsOfferedIt() {
        #expect(row(.expired, lacksMemberID: false).offersRelogin)
    }

    @Test func theModelPublishesTheStoredJarsMemberIDState() async throws {
        let imported = Fake.account("user1", main: true)
        var fresh = Fake.account("user2")
        fresh.cookies.append(Self.memberID)
        var lapsed = Fake.account("user3")
        lapsed.cookies.append(Self.lapsedMemberID)
        let model = makeModel(store: try InMemoryCredentialStore(accounts: [imported, fresh, lapsed]))
        // Rows exist once the store is read.
        await model.restore()
        #expect(model.rows.count == 3)
        let byID = Dictionary(uniqueKeysWithValues: model.rows.map { ($0.id, $0.lacksMemberID) })
        #expect(byID == ["user1": true, "user2": false, "user3": true])
    }
}
