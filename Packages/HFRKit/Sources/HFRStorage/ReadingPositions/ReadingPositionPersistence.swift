// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// The reading positions' file: the one small-store file persistence, in the form the first release wrote (dates as
/// seconds since 1970).
public typealias FileReadingPositionPersistence = FileSmallStorePersistence<ReadingPositionDocument>

/// Memory persistence of the reading positions, for tests and previews.
public typealias InMemoryReadingPositionPersistence = InMemorySmallStorePersistence<ReadingPositionDocument>
