// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// A named part of the cache directory. Each area has its own folder and its own eviction policy.
public enum CacheArea: String, Sendable, CaseIterable {
    /// Avatar image files, keyed by pseudo. Same folder name as the legacy app (`Caches/cache/avatars`).
    case avatars
    /// Rendered topic pages written for a web view, and other short-lived files.
    case topicPages = "pages"
    /// Topic pages an earlier build saved for reading without network (LOT-068; the feature is gone, #1948): the app empties
    /// it at launch.
    case offlineTopics = "offline"

    /// The eviction policy applied at launch.
    public var evictionPolicy: CacheEvictionPolicy {
        switch self {
        case .avatars: .avatars
        case .topicPages: .topicPages
        case .offlineTopics: .offlineTopics
        }
    }
}
