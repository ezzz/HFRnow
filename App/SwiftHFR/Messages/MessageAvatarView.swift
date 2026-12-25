import HFRStorage
import SwiftUI
import UIKit

// Port of HFRswift/Swift/MPListView.swift (MPAvatarView, MPAvatarImageStore, :857-941) @ 87fe0d1c, with legacy's own images
// (`SuperHFRplus/Assets/UI/avatar_male_gray_on_{light,dark}_48x48`, `group_{light,dark}`, #2054). Differences: the avatar cache is
// filled by `AvatarStore` from the pages read, and the legacy app's files are adopted when the cache has none (GAP-230, #714); a
// correspondent still missing is looked up on their profile while the row is shown (`MemberAvatarPrefetcher`, #714).
/// The interlocutor's avatar from the avatar cache (LOT-066), legacy's grey silhouette when the cache has none, its group picture for a
/// group thread; the row sets its size. It reads the cache, which `AvatarStore` fills, and reads it again when the store's generation
/// changes; on a miss for a one-to-one row it asks `MemberAvatarPrefetcher` to look the member up (#714).
struct MessageAvatarView: View {
    let pseudo: String?
    let isGroup: Bool
    @State private var image: UIImage?
    @Environment(\.avatarRefresh) private var refresh
    @Environment(\.memberAvatars) private var prefetcher

    var body: some View {
        Group {
            if let image, !isGroup {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(Self.placeholder(isGroup: isGroup)).resizable().scaledToFill()
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(Circle())
        .overlay { Circle().stroke(Color(uiColor: .tertiaryLabel), lineWidth: 1) }
        .accessibilityHidden(true)
        .task(id: TaskKey(pseudo: pseudo, generation: refresh?.generation ?? 0)) {
            let loaded = isGroup ? nil : await Self.cachedImage(pseudo: pseudo)
            // The detached read is not cancelled with the task: a slow old read must not replace the current row's image.
            guard !Task.isCancelled else { return }
            image = loaded
            // A one-to-one correspondent with no cached avatar: looked up while the row is shown (the task ends with the row).
            // The store's write bumps the generation, which runs this task again and reads the new file.
            if loaded == nil, !isGroup, let pseudo, let prefetcher { await prefetcher.prefetch(pseudo: pseudo) }
        }
    }

    /// The picture of a row without an avatar, in the asset catalog, for light and dark.
    static func placeholder(isGroup: Bool) -> String { isGroup ? "MPGroup" : "MPSilhouette" }

    /// Re-runs the cache read for another pseudo or after the store wrote an avatar.
    private struct TaskKey: Equatable {
        let pseudo: String?
        let generation: Int
    }

    /// Decodes the cached file off the main actor; a missing, unreadable or non-image file is no avatar.
    private static func cachedImage(pseudo: String?) async -> UIImage? {
        guard let pseudo, !pseudo.isEmpty else { return nil }
        return await Task.detached {
            // The cache first, then the file the legacy app cached under another name (#714): adopted once, then read as ours.
            guard let entry = try? AvatarCache(cache: .standard).entryAdoptingLegacy(forPseudo: pseudo, accepting: AvatarImage.isDecodable),
                  let data = try? Data(contentsOf: entry.fileURL) else { return nil }
            return UIImage(data: data)
        }.value
    }
}
