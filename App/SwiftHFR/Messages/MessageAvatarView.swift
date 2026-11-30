import HFRStorage
import SwiftUI
import UIKit

// Port of HFRswift/Swift/MPListView.swift (MPAvatarView, MPAvatarImageStore) @ 2440d79 and @ 87fe0d1c (`:911-917`).
// Differences: the avatar cache is filled by
// `AvatarStore` from the pages read, and the legacy app's files are adopted when the cache has none (GAP-230, #714); a correspondent
// still missing is looked up on their profile while the row is shown (`MemberAvatarPrefetcher`, #714); the placeholder is
// a monogram, not a grey disc.
/// The interlocutor's avatar from the avatar cache (LOT-066), a monogram when the cache has none, a group icon for a group
/// thread; the row sets its size (LOT-169 density). It reads the cache, which `AvatarStore` fills, and reads it again when the
/// store's generation changes; on a miss for a one-to-one row it asks `MemberAvatarPrefetcher` to look the member up (#714).
struct MessageAvatarView: View {
    let pseudo: String?
    let isGroup: Bool
    @State private var image: UIImage?
    @Environment(\.avatarRefresh) private var refresh
    @Environment(\.memberAvatars) private var prefetcher
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if isGroup {
                groupPlaceholder
            } else if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                monogram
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

    /// Re-runs the cache read for another pseudo or after the store wrote an avatar.
    private struct TaskKey: Equatable {
        let pseudo: String?
        let generation: Int
    }

    /// The system's label levels by name, not `.quaternary` / `.secondary`: a gallery theme's `themedRowText()` sets the row's primary
    /// and secondary styles, which turns every deeper hierarchical level into the same colour and left a bare disc (#1465).
    private var groupPlaceholder: some View {
        Circle().fill(Color(uiColor: .quaternaryLabel)).overlay {
            Image(systemName: "person.2.fill").resizable().scaledToFit().foregroundStyle(Color(uiColor: .secondaryLabel)).padding(8)
        }
    }

    private var monogram: some View {
        let dark = colorScheme == .dark
        let mark = Monogram(pseudo: pseudo ?? "")
        return Circle().fill(Self.color(mark.background(dark: dark))).overlay {
            // The inset follows the avatar's size: a fixed one leaves no room for the initials of a compact row at a small text scale.
            GeometryReader { proxy in
                Text(mark.initials)
                    .font(.system(size: 100, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.01)
                    .lineLimit(1)
                    .foregroundStyle(Self.color(Monogram.foreground(dark: dark)))
                    .padding(proxy.size.width * 0.18)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
    }

    private static func color(_ rgb: Monogram.RGB) -> Color {
        Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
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
