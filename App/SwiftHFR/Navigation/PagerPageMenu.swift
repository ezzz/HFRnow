import SwiftUI

/// The « n / m » of a list's pager and the title line of a paged list. Pure, so every list gets the same text.
struct PagerPageMenu: Equatable {
    /// The page on screen (1-based).
    let current: Int
    /// The last page (at least `current`).
    let total: Int
    /// Whether `total` is the real last page; false when it is only the last page HFR's pager window links to (a lower bound).
    let isExact: Bool

    /// Creates the rules; a `total` below `current` or below 1 is raised to it.
    init(current: Int, total: Int, isExact: Bool = true) {
        self.current = max(current, 1)
        self.total = max(total, self.current)
        self.isExact = isExact
    }

    /// The page picker is offered when there is another page to go to.
    var canChoosePage: Bool { total > 1 || !isExact }

    /// « n / m » (« m+ » on a lower bound), legacy's pager text (`MainWindow.swift:1044-1049` @ 87fe0d1c).
    var label: String { fraction }

    /// « Page x / y » (« y+ » on a lower bound) as legacy's title line (`MainWindow.swift:412-418` @ 87fe0d1c, #1693).
    var titleLine: String { "Page " + fraction }

    private var fraction: String { "\(current) / \(total)" + (isExact ? "" : "+") }
}

/// What the pager asks the list for. The steps keep each list's own rule for them; a picked page is always exactly that page.
enum PagerJump: Equatable, Sendable {
    case first, previous, next, last
    case page(Int)
}

/// Legacy's « n / m » button between the arrows (`MainWindow.swift:1044-1051` @ 87fe0d1c): a tap opens the page picker sheet
/// (`ReaderPageSheet`, the port of legacy's `TopicPagePickerSheet`, `MainWindow.swift:923-930`), a plain label when the list
/// cannot jump. Its frame is at least the 44 pt hit region of the HIG (#1155).
struct PagerPageButton: View {
    let current: Int
    let total: Int
    var isExact = true
    /// A spinner replaces the text and the button is off while a page loads.
    var isLoading = false
    /// Called with the page picked; nil makes « n / m » a plain label.
    let onJump: (@MainActor (PagerJump) -> Void)?
    @State private var isPicking = false

    var body: some View {
        let menu = PagerPageMenu(current: current, total: total, isExact: isExact)
        if let onJump, menu.canChoosePage {
            Button { isPicking = true } label: { label(menu) }
                .buttonStyle(.plain)
                .disabled(isLoading)
                .accessibilityHint("Choisir une page")
                .sheet(isPresented: $isPicking) {
                    ReaderPageSheet(currentPage: menu.current, maxPage: menu.total) { onJump(.page($0)) }
                }
        } else {
            label(menu)
        }
    }

    private func label(_ menu: PagerPageMenu) -> some View {
        Group {
            if isLoading { ProgressView() } else { Text(menu.label) }
        }
        .font(.footnote.monospacedDigit().bold())
        .foregroundStyle(.primary.opacity(0.72))
        .frame(minWidth: 74, minHeight: 44)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            isLoading ? "Chargement"
                : menu.isExact ? "Page \(menu.current) sur \(menu.total)" : "Page \(menu.current), au moins \(menu.total) pages"
        )
    }
}
