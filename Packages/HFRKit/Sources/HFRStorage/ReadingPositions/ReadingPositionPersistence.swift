/// The reading positions' file: the one small-store file persistence, in the form the first release wrote (dates as
/// seconds since 1970).
public typealias FileReadingPositionPersistence = FileSmallStorePersistence<ReadingPositionDocument>

/// Memory persistence of the reading positions, for tests and previews.
public typealias InMemoryReadingPositionPersistence = InMemorySmallStorePersistence<ReadingPositionDocument>
