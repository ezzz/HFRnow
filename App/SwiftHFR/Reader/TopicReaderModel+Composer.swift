import Foundation
import SwiftUI

/// A composer the reader presents over its page (#653): the reply, the edit of a message, the MP of the author menu.
enum ReaderComposer: Hashable, Sendable {
    case reply
    case edit
    case privateMessage
}

/// The page under an open composer (#653, operator 2026-11-10): its taps and actions are ignored while the composer is open. A
/// link, a message menu, a video, a quote, the reply button, a page change or a refresh would navigate, open a menu, start a
/// second composer or reload the page underneath the text being written. The reading position goes on; nothing is cancelled or
/// stopped.
extension TopicReaderModel {
    /// A composer is open over this reader: the page's taps and actions do nothing until it closes.
    var suspendsPageInteractions: Bool { !openComposers.isEmpty }

    /// Nothing holds the reader's one composer slot (#1190): no composer open, none being prepared (a quote or an edit form in
    /// flight, `isLoadingQuote`), no reply handed to the screen and not yet shown. Every way to open a composer asks it first.
    var composerSlotIsFree: Bool { !suspendsPageInteractions && !isLoadingQuote && pendingReply == nil }

    /// "Citer extrait" and "Citer gras" in the selection menu: the page can quote and no composer is open over it.
    var offersSelectionQuote: Bool { canQuote && !suspendsPageInteractions }

    /// "Sondage" in the top bar: the page has a poll and no composer is open over it (a second sheet would not show).
    var offersPoll: Bool { page?.poll != nil && !suspendsPageInteractions }

    /// How that button looks: a vote waits or only results; nil when it is not offered.
    var pollButtonStyle: PollButtonStyle? { offersPoll ? page?.poll.map(PollButtonStyle.init) : nil }

    /// "Marquer comme non lu" in the "…" overflow: the page carries HFR's link and no composer is open over it.
    var offersMarkUnread: Bool { page?.markUnreadURL != nil && !suspendsPageInteractions }
}

/// Applies the suspension to the reader's screen: the web view drops the page's taps, the selection menu loses its quotes, and
/// the back button is hidden (going back would drop the composer with its text). Also reports the edit composer, whose presenter
/// (`ReaderEditFlow`) does not hold the reader.
struct ReaderComposerGuard: ViewModifier {
    let model: TopicReaderModel
    let controller: ReaderWebController?
    /// "Editer" has its composer open.
    let isEditing: Bool
    /// A sheet of the reader's screen is open: a filter's batch waits for it (#2031).
    let isCovered: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: isEditing, initial: true) { _, isOpen in model.composer(.edit, isOpen: isOpen) }
            .onChange(of: isCovered, initial: true) { _, isOpen in model.cover(.sheet, isOpen: isOpen) }
            .onChange(of: model.suspendsPageInteractions) { _, suspended in
                controller?.ignoresPageTaps = suspended
                controller?.offersSelectionQuote = model.offersSelectionQuote
            }
            .navigationBarBackButtonHidden(model.suspendsPageInteractions)
    }
}
