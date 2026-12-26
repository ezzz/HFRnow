// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import HFRNetwork

/// Why a write that may have reached HFR is not reported as done: one type for every write (#1544), named after each
/// flow by `PostingUncertainty`, `TopicFlagUncertainty`, `MPThreadDeleteUncertainty` and `PollVoteUncertainty`.
public enum WriteUncertainty: Sendable, Equatable {
    /// The exchange failed after the request was handed to the network (timeout, lost connection, cancellation, HTTP
    /// error): HFR may have done the write.
    case transport(NetworkError)
    /// HFR answered a page that is neither a confirmation of this write nor a refusal (a redirect, another page, another
    /// context's confirmation); `message` is its `.hop` text, if any.
    case unrecognizedAnswer(message: String?)
    /// HFR confirmed something, but not this write (another write's sentence, or this one's with a refresh to another
    /// page); `message` is HFR's sentence. Optional for `PostingUncertainty`'s callers (the composer's texts match on
    /// it); since #1544 every write sets it. A vote never gives this case: its sentence is its own (`Context.pollVote`).
    case unexpectedConfirmation(message: String?)
}

/// Why a write that may have reached HFR is not reported as done (`WriteUncertainty`).
public typealias PostingUncertainty = WriteUncertainty
/// Why a flag write that may have reached HFR is not reported as done (`WriteUncertainty`).
public typealias TopicFlagUncertainty = WriteUncertainty
/// Why an MP thread delete that may have reached HFR is not reported as done (`WriteUncertainty`).
public typealias MPThreadDeleteUncertainty = WriteUncertainty
/// Why a vote that may have reached HFR is not reported as done (`WriteUncertainty`).
public typealias PollVoteUncertainty = WriteUncertainty
