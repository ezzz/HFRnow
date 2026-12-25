// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import HFRModels
import HFRNetwork
import HFRParsing

/// A REST failure of `RESTBrowsingClient` or `RESTFlagBucketClient`, before it is turned into an HTML fallback or an error
/// (LOT-057, #1550).
enum RESTFailure: Error {
    case network(NetworkError)
    case response(ParsingError)
    case refused(code: Int)
    /// HFR's stale-session page instead of JSON (`R830t`), to the account's current cookies: `RESTFlagBucketClient` only,
    /// `RESTBrowsingClient` sends no cookie.
    case sessionExpired(SessionExpiry)

    /// Runs a JSON read, whose failure is a `response` one.
    static func reading<Value>(_ read: () throws(ParsingError) -> Value) throws(RESTFailure) -> Value {
        do {
            return try read()
        } catch {
            throw .response(error)
        }
    }

    /// The error of a call without fallback.
    var withoutFallback: RESTBrowsingError {
        switch self {
        case .network(let network): .network(network)
        case .response(let parsing): .response(parsing)
        case .refused(let code): .refused(code: code)
        case .sessionExpired(let reason): .sessionExpired(reason)
        }
    }

    /// The fallback's reason, or the error that ends the call: a cancellation, an offline device or a timeout (the HTML page
    /// would meet the same network), or an expired session.
    func fallbackReason() throws(RESTBrowsingError) -> RESTFallbackReason {
        switch self {
        case .network(let error):
            switch error {
            case .cancelled, .offline, .timedOut: throw .network(error)
            default: return .network(error)
            }
        case .response(let error):
            return .response(error)
        case .refused(let code):
            return .refused(code: code)
        case .sessionExpired(let reason):
            throw .sessionExpired(reason)
        }
    }
}
