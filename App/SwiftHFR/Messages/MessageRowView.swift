import HFRModels
import SwiftUI

// Port of HFRswift/Swift/MPListView.swift (MPRowView) @ 87fe0d1c (earlier pointer: @ 2440d79). Differences: one info line under the title
// (`MessageRowInfoLine`, #900; legacy `MPListView.swift:775-793`, laid out by `TopicRowView`'s bottom row); unread from the member's icon
// state (GAP-111), shown by the title alone as legacy, no dot and no row tint (GAP-227, #1931); a stronger secondary colour for read
// titles in light (#651, GAP-227); "non lu" capsule for the correspondent's state (GAP-111), legacy's (`NonLuCapsule`, #1931); at
// accessibility sizes the avatar sits on a line above the text and the capsule above the title (#1439).
/// One conversation row: avatar, subject, interlocutor(s), last message. Pure display.
struct MessageRowView: View {
    let thread: PrivateMessageThread
    /// The member's unread state as the list shows it (HFR's, until the thread is opened).
    let isUnread: Bool
    /// A group row's MPStorage position, `⚑ <page> / <max>` (LOT-130); nil shows the interlocutors.
    var flagLabel: String?
    /// The time the last message's age is told against; nil reads the clock when the row is drawn. The list passes its load's
    /// time, so a row kept by SwiftUI and one drawn again agree (#1510).
    var now: Date?
    @Environment(\.listDensity) private var density
    @Environment(\.textScale) private var scale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 1 at the default Dynamic Type size; multiplies the avatar size.
    @ScaledMetric(relativeTo: .body) private var dynamicType: CGFloat = 1

    var body: some View {
        let spacing = scale.scaled(dynamicType * (density == .compact ? 8 : 12))
        Group {
            // HIG (Typography): at accessibility sizes, content laid out side by side is stacked, so the title takes the row's
            // whole width instead of the column the avatar leaves it (#1439: one word per line).
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: density.lineSpacing) {
                    avatar
                    textColumn
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: spacing) {
                    avatar
                    textColumn.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Self.accessibilityValue(of: thread, isUnread: isUnread))
        .listRowInsets(density.rowInsets)
    }

    private var avatar: some View {
        let subject = Self.avatarSubject(of: thread)
        return MessageAvatarView(pseudo: subject.pseudo, isGroup: subject.isGroup).frame(width: avatarSide, height: avatarSide)
    }

    /// The shared title + info line row (#1551): the capsule before the title (above it at accessibility sizes), the title in the
    /// read or unread tone, and legacy's bottom row (`MPListView.swift:840-841`): interlocutor or group flag on the left, « last
    /// poster - time » on the right.
    private var textColumn: some View {
        let info = MessageRowInfoLine.make(thread: thread, flagLabel: flagLabel, now: now ?? .now)
        return TitledInfoRow(
            title: thread.summary.displayTitle, titleWeight: titleTone.weight, titleStyle: titleTone.style,
            info: RowInfo(
                leading: info.leading, leadingSpoken: info.leading.map(MessageRowInfoLine.spokenLeading), trailing: info.trailing
            )
        ) {
            if let label = MessageRowView.unreadByLabel(thread) {
                // The correspondent's state, not the member's: legacy's leading badge.
                NonLuCapsule(isViewed: !isUnread).accessibilityLabel(label)
            }
        }
    }

    /// The capsule's spoken label when the correspondent has not read the thread, else nil (#579).
    static func unreadByLabel(_ thread: PrivateMessageThread) -> String? {
        guard thread.isUnreadByOthers else { return nil }
        let names = thread.unreadBy.joined(separator: ", ")
        return names.isEmpty ? "Non lu par le destinataire" : "Non lu par \(names)"
    }

    /// What the avatar shows (#714): the correspondent of a one-to-one thread, never the account's own pseudo (the list's
    /// starter cell names the other member), and the group icon for a group, whether the parser read the tooltip or only
    /// HFR's "Interlocuteurs multiples" label (legacy `MPListView.swift:895-901` @ `87fe0d1c`, which tests the word "multiples";
    /// here the whole label, so a member whose pseudo holds that word keeps their avatar). A blank name has no avatar:
    /// the view then draws the monogram.
    nonisolated static func avatarSubject(of thread: PrivateMessageThread) -> (pseudo: String?, isGroup: Bool) {
        let label = "Interlocuteurs multiples"
        let candidate = thread.interlocutors.first ?? thread.summary.starterOrInterlocutors
        let name = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        if thread.isGroup || name.caseInsensitiveCompare(label) == .orderedSame { return (nil, true) }
        return (name.isEmpty ? nil : name, false)
    }

    /// What VoiceOver hears besides the row's text. « Non lu »: the title's weight and colour alone show it (#1931). A group: its
    /// icon is hidden from VoiceOver and the visible row no longer says « Interlocuteurs multiples » (#900), so the state is spoken
    /// (#1158; legacy read that text, `MPListView.swift:775-787` @ 87fe0d1c).
    static func accessibilityValue(of thread: PrivateMessageThread, isUnread: Bool) -> String {
        [isUnread ? "Non lu" : nil, avatarSubject(of: thread).isGroup ? "Conversation de groupe" : nil]
            .compactMap { $0 }.joined(separator: ", ")
    }

    /// Primary and semibold when unread, secondary and regular when read (#651).
    private var titleTone: MessageTitleTone { .of(isUnread: isUnread) }

    /// Capped, so an accessibility size leaves the text its room.
    private var avatarSide: CGFloat { min(scale.scaled(dynamicType * density.avatarSize), 64) }
}
