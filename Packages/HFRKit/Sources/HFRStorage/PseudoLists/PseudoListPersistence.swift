// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// The pseudo lists' file: the one small-store file persistence, in the form the first release wrote (pretty-printed).
public typealias FilePseudoListPersistence = FileSmallStorePersistence<PseudoListDocument>

/// Memory persistence of the pseudo lists, for tests and previews.
public typealias InMemoryPseudoListPersistence = InMemorySmallStorePersistence<PseudoListDocument>
