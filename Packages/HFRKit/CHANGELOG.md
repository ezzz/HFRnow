# HFRKit core changelog

Changes to the versioned core of HFRKit ([ENGINE.md](ENGINE.md) §Scope), in the
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format; versions follow [SemVer](https://semver.org/) as
ENGINE.md §Version defines it. Each entry: `- <sentence> (#PR, upstream)`, plus `— persisted format` when it changes
one. Theme, Settings and HFRStorage are local to each app and never appear here.

## [Unreleased]

## [1.0.0] - 2026-12-21

### Added

- `UserAgent`: one stable `User-Agent`, handed over by the app at launch, sent on every forum request by
  `URLSessionTransport`, `AnonymousTransport` and the session configuration (#1062, upstream).
- `AQWriteLimit`: at most two AQ writes, creations and additions alike, in any 90 s window, so a device stays one
  short of the AQ service's anti-flood ban; `AQClient.init` takes it (`writeLimit:`, default `.shared`) and refuses a
  write over it with the new case `AQCreateError.tooSoon(retryAfter:)`, which an exhaustive `switch` must handle
  (#1068, upstream).
- `AQFeedItem.reportCount` (« signalée N fois »), read by `AQFeedParser`; `AQClient.isConfirmed(_:)`,
  `confirmedReportCount` and `newCount(in:since:confirmedOnly:)` (#1070, upstream) — persisted format: the new field
  is optional, an item saved before decodes unchanged.
- Capture `T1071a`, an AQ feed with alerts reported twice or more, and its parser tests (#1075, upstream).

## [0.9.0] - 2026-12-11

The core at `fork-base` (`b1655a1`), the commit both HFR β and Super HFR+ start from. No entry: the history before it
is the lots of [docs/LOTS.md](../../docs/LOTS.md).
