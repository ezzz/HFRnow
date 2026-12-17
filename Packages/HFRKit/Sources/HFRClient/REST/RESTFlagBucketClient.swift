// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import HFRParsing

/// One of the account's flag buckets of the REST API (redface2 E1, LOT-057), and the `owntopic` filter of the favourites
/// page read when the REST answer fails.
///
/// The two may not list the same topics: `forum1f.php?owntopic=1` showed only the topics with news (44 of 57 in one
/// category, HFR-PROTOCOL §6c "What `forum1f.php` drops", a run observation), and how a bucket compares is not captured
/// (#830). A result says which source it came from.
public enum RESTFlagBucket: String, Sendable, CaseIterable {
    /// `topics/participated/` (`R335a`): the topics the member took part in, flags and favourites (`owntopic=1`).
    case participated
    /// `topics/read/` (`R335b`): the topics the member has read, "Vos sujets" (`owntopic=2`, `R603e`).
    case read
    /// `topics/favorites/` (`R335c`): the favourites (`owntopic=3`).
    case favorites

    /// The favourites page filter of the same bucket. `flag_owntopic` (`R335a`-`R335c`) numbers the flags as `owntopic`
    /// does, 1 a flag and 3 a favourite; redface2 C12 maps the three buckets the same way, `read` to 2.
    public var filter: TopicListFilter {
        switch self {
        case .participated: .flagged
        case .read: .read
        case .favorites: .favorites
        }
    }
}

/// Reads the account's flag buckets from the JSON REST API, with the favourites page as fallback (LOT-057).
///
/// The REST answer is the whole bucket in one GET (`R335a`-`R335c`; HFR serves no page 2, `R335d`), grouped by category: it
/// becomes the `FavoritesPage` the favourites page gives (`FavoritesParser`, LOT-024). When the REST exchange or its JSON
/// fails, `forum1f.php?owntopic=<1|2|3>` is read instead, and the result says so; a cancelled task, an offline device or a
/// timeout end the call instead, as in `RESTBrowsingClient`.
///
/// Like `FlaggedTopicsPoll`, every request runs in an ephemeral probe `HFRSession` seeded with a snapshot of the account's
/// cookies, and nothing is written back: the account session is only read. No request follows a redirect, so the cookies
/// never reach a topic page, the only page known to move a flag (E25). HFR's stale-session page on the fallback throws
/// `.sessionExpired`, under `FlaggedTopicsPoll`'s rule.
public struct RESTFlagBucketClient: Sendable {
    private let probes: AccountProbe.Source

    /// Creates a client that reads with the cookies of `session`, without ever changing it.
    public init(session: HFRSession) {
        self.probes = AccountProbe.Source(account: session, makeProbe: nil)
    }

    /// Creates a client with another probe factory (tests).
    init(session: HFRSession, makeProbe: @escaping @Sendable ([StoredCookie]) -> any HTTPTransport) {
        self.probes = AccountProbe.Source(account: session, makeProbe: makeProbe)
    }

    /// The transport the client sends through (`AccountProbe.Source`).
    func probe(cookies: [StoredCookie]) -> any HTTPTransport {
        probes.transport(cookies: cookies)
    }

    /// The topics of `bucket`, grouped by category (`R335a`-`R335c`), or the favourites page of the same filter when the
    /// REST answer fails.
    ///
    /// - Parameter postsPerPage: the account's posts per page (`topicpp`, profile page 3, `R55-p3`, E19), which sets each
    ///   REST row's page count and last page; the JSON's own page size (40, `links.posts.href`) is not the account's. No
    ///   reader of `topicpp` exists yet (#833): a caller with only the anonymous 40 gets wrong last pages for an account
    ///   with another setting. A value below 1 is `invalidTarget`, before any request.
    ///
    /// A REST row carries no flag link: it opens at its last page, and its read state is unknown (see the spec). A
    /// fallback page may hold a `notice` instead of sections (`R12`, logged out): as with `FavoritesParser`, the caller
    /// decides from its session.
    /// - Throws: `network` or `page` when the fallback fails too, `network` alone when no fallback is tried,
    ///   `sessionExpired` when the fallback is HFR's stale-session page to the account's current cookies (`R70b`).
    public func topics(
        in bucket: RESTFlagBucket, postsPerPage: Int
    ) async throws(RESTBrowsingError) -> RESTBrowsingResult<FavoritesPage> {
        guard postsPerPage >= 1 else { throw .invalidTarget }
        // One seed and one probe for the REST read and its fallback.
        let probe = await probes.open()
        let reason: RESTFallbackReason
        do throws(RESTFailure) {
            let data = try await json(RESTHref.Target(uri: RESTHref.bucketURI(bucket)), on: probe)
            let page = try RESTFailure.reading { () throws(ParsingError) in
                try RESTDocument.bucket(from: data, bucket: bucket, postsPerPage: postsPerPage)
            }
            return RESTBrowsingResult(value: page, source: .rest)
        } catch {
            reason = try error.fallbackReason()
        }
        return RESTBrowsingResult(value: try await favoritesPage(bucket, on: probe), source: .html(reason))
    }

    // MARK: - Implementation

    /// Sends the REST GET; a redirect is a failure, since HFR answers in place (`R335a`-`R335e`), and so is an error answer
    /// (`R57i`). HFR answers a stale session with its `.hop` page instead of JSON (`R830t`): `sessionExpired` under
    /// `FlaggedTopicsPoll`'s rule, else (the session changed meanwhile) a failure like any page that is not JSON.
    private func json(_ target: RESTHref.Target, on probe: AccountProbe) async throws(RESTFailure) -> Data {
        guard !Task.isCancelled else { throw .network(.cancelled) }
        let answer: AccountProbe.Answer
        do throws(NetworkError) {
            answer = try await probe.read(RESTHref.request(for: target))
        } catch {
            throw .network(error)
        }
        let response = answer.response
        guard !response.isRedirect else { throw .network(.httpStatus(code: response.statusCode, url: response.url)) }
        if let reason = answer.expiry { throw .sessionExpired(reason) }
        if let code = RESTDocument.errorCode(in: response.body) { throw .refused(code: code) }
        return response.body
    }

    /// The favourites page of `bucket`, served in place (`R10`, `R603e`), read with `FavoritesParser`.
    private func favoritesPage(_ bucket: RESTFlagBucket, on probe: AccountProbe) async throws(RESTBrowsingError) -> FavoritesPage {
        let answer: AccountProbe.Answer
        do throws(NetworkError) {
            var request = try HFREndpoint.favorites(filter: bucket.filter)
            // A redirect is not the list: refuse it below instead of sending the cookies on to wherever it leads.
            request.redirectPolicy = .doNotFollow
            answer = try await probe.read(request)
        } catch {
            throw .network(error)
        }
        // Unlike the polls, a session that changed meanwhile gets no verdict from an answer to its old cookies but the
        // page is read as is (a `.hop` notice the caller judges from its session).
        if let reason = answer.expiry { throw .sessionExpired(reason) }
        guard answer.isServedInPlace else {
            throw .page(.malformed("the favourites page was not served in place (status \(answer.page.statusCode))"))
        }
        do {
            return try FavoritesParser.parse(answer.page.text)
        } catch {
            throw .page(error)
        }
    }
}
