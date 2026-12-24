import Foundation
import HFRClient
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import Testing

@MainActor
struct LoginModelTests {
    @Test func submitNeedsBothFieldsAndNoRunningAttempt() {
        let model = LoginModel(target: .newAccount, accounts: makeModel(store: InMemoryCredentialStore()))
        #expect(!model.canSubmit)
        model.pseudo = "   "
        model.password = "fake-password"
        #expect(!model.canSubmit)
        model.pseudo = "user1"
        model.password = ""
        #expect(!model.canSubmit)
        model.password = "fake-password"
        #expect(model.canSubmit)
    }

    /// #1930: legacy's wording (`MainWindow.swift:286`, `AddAccountView.swift:30` @ 87fe0d1c) in the menu, as the form's title and in
    /// the messages that send the user to that entry.
    @Test func theFormAndTheMessagesSayAjouterUnPseudo() {
        #expect(AccountMessages.addAccount == "Ajouter un pseudo")
        let model = LoginModel(target: .newAccount, accounts: makeModel(store: InMemoryCredentialStore()))
        #expect(model.title == "Ajouter un pseudo")
        #expect(AccountMessages.message(for: LoginError.accountMismatch)?.contains("« Ajouter un pseudo »") == true)
        #expect(AccountMessages.message(for: CredentialStoreError.corrupted).contains("« Ajouter un pseudo »"))
    }

    @Test func refusedLoginShowsWhyAndKeepsTheFields() async {
        let accounts = makeModel(store: InMemoryCredentialStore(), login: ScriptedLogin([.failure(.invalidCredentials)]))
        let model = LoginModel(target: .newAccount, accounts: accounts)
        model.pseudo = "user1"
        model.password = "fake-password"

        model.submit()
        #expect(model.isSubmitting)
        #expect(!model.canSubmit)
        await model.waitForSubmission()

        #expect(model.errorMessage == AccountMessages.message(for: LoginError.invalidCredentials))
        #expect(!model.isSubmitting)
        #expect(!model.didSucceed)
        #expect(model.password == "fake-password")
        #expect(accounts.rows.isEmpty)
    }

    @Test func successfulLoginClearsThePasswordAndFinishes() async {
        let accounts = makeModel(store: InMemoryCredentialStore(), login: ScriptedLogin([.success(
            userKey: "user1", displayName: "user1", cookies: Fake.cookies(user: "user1"), hashCheck: "h", avatarURL: nil
        )]))
        let model = LoginModel(target: .newAccount, accounts: accounts)
        model.pseudo = "user1"
        model.password = "fake-password"

        model.submit()
        await model.waitForSubmission()

        #expect(model.didSucceed)
        #expect(model.password.isEmpty)
        #expect(model.errorMessage == nil)
        #expect(accounts.current?.id == "user1")
    }

    @Test func cancelledLoginShowsNothing() async {
        let accounts = makeModel(store: InMemoryCredentialStore(), login: ScriptedLogin([.failure(.network(.cancelled))]))
        let model = LoginModel(target: .newAccount, accounts: accounts)
        model.pseudo = "user1"
        model.password = "fake-password"
        model.submit()
        await model.waitForSubmission()
        #expect(model.errorMessage == nil)
        #expect(!model.didSucceed)
        #expect(!model.isSubmitting)
    }

    @Test func reloginShowsTheAccountAndLocksThePseudo() {
        let model = LoginModel(
            target: .existing(id: "user%20two", displayName: "user two"), accounts: makeModel(store: InMemoryCredentialStore())
        )
        #expect(model.pseudo == "user two")
        #expect(!model.canEditPseudo)
    }

    // MARK: - Store problem (#1951: its way out moved from the « Comptes » screen to the login form)

    @Test func anUnreadableStoreIsShownRefusesTheLoginUntouchedAndIsErasedOnRequest() async {
        let garbage = Data("not json".utf8)
        let store = InMemoryCredentialStore(envelope: garbage)
        let success = LoginScript.success(
            userKey: "user1", displayName: "user1", cookies: Fake.cookies(user: "user1"), hashCheck: "h", avatarURL: nil
        )
        let accounts = makeModel(store: store, login: ScriptedLogin([success, success]))
        await accounts.restore()
        let model = LoginModel(target: .newAccount, accounts: accounts)
        #expect(model.storeProblem == .corrupted)

        model.pseudo = "user1"
        model.password = "fake-password"
        model.submit()
        await model.waitForSubmission()
        #expect(model.errorMessage == AccountMessages.message(for: CredentialStoreError.corrupted))
        #expect(!model.didSucceed)
        #expect(store.envelope == garbage)

        await model.eraseStoredAccounts()
        #expect(model.storeProblem == nil)
        #expect(store.envelope == nil)

        model.submit()
        await model.waitForSubmission()
        #expect(model.didSucceed)
        #expect(accounts.rows.map(\.id) == ["user1"])
    }

    @Test func anUnavailableStoreIsShownAndClearedByRetry() async throws {
        let store = try FlakyStore(accounts: [Fake.account("user1", main: true)])
        store.failWrites.withLock { $0 = true }
        let accounts = makeModel(store: store, checker: ScriptedChecker(["user1": .valid], refreshedPass: "fake-pass-2"))
        await accounts.restore()
        let model = LoginModel(target: .newAccount, accounts: accounts)
        #expect(model.storeProblem == .unavailable(status: -25_308))

        store.failWrites.withLock { $0 = false }
        await model.retryRestore()
        #expect(model.storeProblem == nil)
        #expect(!model.isRestoring)
    }
}

struct AccountMessagesTests {
    @Test func everyLoginErrorSaysWhatToDoExceptACancellation() {
        let errors: [LoginError] = [
            .missingCredentials, .invalidCredentials, .unrecognizedResponse, .missingIdentityCookie, .accountMismatch,
            .missingHashCheck, .network(.offline), .network(.timedOut), .network(.transport(code: -1)), .network(.invalidResponse),
            .network(.invalidRequest(reason: "x")), .network(.httpStatus(code: 503, url: URL(filePath: "/")))
        ]
        let messages = errors.compactMap { AccountMessages.message(for: $0) }
        #expect(messages.count == errors.count)
        #expect(Set(messages).count == messages.count - 2) // transport, invalidResponse and invalidRequest share one text
        #expect(AccountMessages.message(for: LoginError.network(.cancelled)) == nil)
        let serverError = LoginError.network(.httpStatus(code: 503, url: URL(filePath: "/")))
        #expect(AccountMessages.message(for: serverError)?.contains("503") == true)
    }

    @Test func storeErrorsAndProblemsHaveTexts() {
        let errors: [CredentialStoreError] = [
            .corrupted, .unsupportedVersion(2), .invalidPseudo, .pseudoMismatch, .keychain(status: -25_308)
        ]
        #expect(errors.allSatisfy { !AccountMessages.message(for: $0).isEmpty })
        #expect(StoreProblem(CredentialStoreError.keychain(status: -25_308)) == .unavailable(status: -25_308))
        #expect(StoreProblem(CredentialStoreError.unsupportedVersion(3)) == .newerVersion)
        #expect(StoreProblem(CredentialStoreError.corrupted) == .corrupted)
        #expect(StoreProblem(CocoaError(.fileWriteNoPermission)) == .unavailable(status: nil))
        #expect(AccountMessages.message(for: AccountActionError.storeFailed)?.isEmpty == false)
        for problem in [StoreProblem.corrupted, .newerVersion, .unavailable(status: -1), .unavailable(status: nil)] {
            #expect(!AccountMessages.message(for: problem).isEmpty)
        }
    }
}

struct AnonymousAvatarLoaderTests {
    private static let avatar = URL(string: "https://forum-images.hardware.fr/images/mesdiscussions-1.jpg")

    @Test(arguments: [
        "http://forum-images.hardware.fr/images/a.jpg",
        "https://forum-images.hardware.fr:8443/images/a.jpg",
        "https://forum-images.hardware.fr.example.com/images/a.jpg",
        "https://forum.hardware.fr/images/a.jpg",
        "https://example.com/a.jpg"
    ])
    func onlyTheForumImageHostOverHTTPSIsFetched(_ address: String) async throws {
        let url = try #require(URL(string: address))
        let transport = MockTransport(replies: [.success(HTTPResponse(statusCode: 200, url: url, body: Data([1])))])
        #expect(await AnonymousAvatarLoader(transport: transport).avatarData(at: url) == nil)
        #expect(await transport.requests.isEmpty)
    }

    @Test func avatarIsFetchedWithoutFollowingRedirects() async throws {
        let url = try #require(Self.avatar)
        let transport = MockTransport(replies: [.success(HTTPResponse(
            statusCode: 200, headers: ["Content-Type": "image/jpeg"], url: url, body: Data([1, 2])
        ))])
        #expect(await AnonymousAvatarLoader(transport: transport).avatarData(at: url) == Data([1, 2]))
        #expect(await transport.requests.map(\.redirectPolicy) == [.doNotFollow])
    }

    @Test func redirectsErrorsAndOversizedBodiesGiveNoAvatar() async throws {
        let url = try #require(Self.avatar)
        let replies: [Result<HTTPResponse, NetworkError>] = [
            .success(HTTPResponse(statusCode: 302, headers: ["Location": "https://example.com/"], url: url)),
            .success(HTTPResponse(statusCode: 404, url: url, body: Data([1]))),
            .success(HTTPResponse(statusCode: 200, headers: ["Content-Type": "image/jpeg"], url: url)),
            .success(HTTPResponse(statusCode: 200, headers: ["Content-Type": "text/html; charset=utf-8"], url: url, body: Data([1]))),
            .success(HTTPResponse(statusCode: 200, url: url, body: Data([1]))),
            .success(HTTPResponse(
                statusCode: 200, headers: ["Content-Type": "image/jpeg"], url: url,
                body: Data(count: AnonymousAvatarLoader.maximumBytes + 1)
            )),
            .failure(.offline)
        ]
        let loader = AnonymousAvatarLoader(transport: MockTransport(replies: replies))
        for _ in replies {
            #expect(await loader.avatarData(at: url) == nil)
        }
    }
}
