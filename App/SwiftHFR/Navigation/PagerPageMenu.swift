import SwiftUI

/// What the « page x / y » pill's menu offers (#968, #980): the four steps and the typed entry, with the bounds that disable them.
/// Pure and list-agnostic, so every list's pager gets the same rules. Port of the page picker of `HFRswift/Swift/MainWindow.swift`
/// (`TopicPagePickerSheet`, `:923-930` @ 87fe0d1c); differences: a menu with the four steps above the typed entry, not a sheet alone.
struct PagerPageMenu: Equatable {
    /// The page on screen (1-based).
    let current: Int
    /// The last page (at least `current`).
    let total: Int
    /// Whether `total` is the real last page; false when it is only the last page HFR's pager window links to (a lower bound).
    let isExact: Bool

    /// Creates the menu rules; a `total` below `current` or below 1 is raised to it.
    init(current: Int, total: Int, isExact: Bool = true) {
        self.current = max(current, 1)
        self.total = max(total, self.current)
        self.isExact = isExact
    }

    var canGoFirst: Bool { current > 1 }
    var canGoPrevious: Bool { current > 1 }
    var canGoNext: Bool { current < total }
    /// Not offered while the last page is only a lower bound.
    var canGoLast: Bool { isExact && current < total }
    /// The typed entry is offered when there is another page to go to.
    var canEnterPage: Bool { total > 1 || !isExact }

    var firstPage: Int { 1 }
    var previousPage: Int { max(current - 1, 1) }
    var nextPage: Int { min(current + 1, total) }
    var lastPage: Int { total }

    /// The typed entry's rule (`PageEntryRule`, shared with the row prompt and the reader's sheet).
    var entryRule: PageEntryRule { PageEntryRule(total: total, isExact: isExact) }

    /// The page a typed entry names, nil when it is refused.
    func page(fromEntry text: String) -> Int? { entryRule.page(fromEntry: text) }

    /// Whether « Aller » may be pressed for `text`: a refused entry never closes the alert.
    func canSubmit(entry text: String) -> Bool { entryRule.canSubmit(entry: text) }

    /// The alert's message: the range the entry must be in (legacy `TopicPagePickerSheet`, `Common.swift:3130` @ 87fe0d1c).
    var entryMessage: String { entryRule.message }

    /// « page x / y », « page x / y+ » when `total` is a lower bound.
    var label: String { "page " + fraction }

    /// « Page x / y » (« y+ » on a lower bound) as legacy's title line (`MainWindow.swift:412-418` @ 87fe0d1c, #1693).
    var titleLine: String { "Page " + fraction }

    private var fraction: String { "\(current) / \(total)" + (isExact ? "" : "+") }
}

/// What the page menu asks for. The steps keep each list's own rule for them; a typed page is always exactly that page.
enum PagerJump: Equatable, Sendable {
    case first, previous, next, last
    case page(Int)
}

/// The « page x / y » pill: a glass capsule that opens the page menu, or a plain capsule when the list cannot jump.
struct PagerPageMenuPill: View {
    let current: Int
    let total: Int
    var isExact = true
    /// A spinner replaces the text and the menu is off while a page loads.
    var isLoading = false
    /// Called with the menu entry chosen or the page typed; nil makes the pill a plain label.
    let onJump: (@MainActor (PagerJump) -> Void)?
    /// Whether the pill draws its own glass capsule. False inside the system bottom bar, whose item group supplies the glass (#1155).
    var drawsGlass = true
    /// The hit region the HIG asks of a button (Buttons): the pill's laid-out frame is the region (#1155).
    static let hitSize: CGFloat = 44
    @State private var isEntering = false
    @State private var entry = ""

    var body: some View {
        let menu = PagerPageMenu(current: current, total: total, isExact: isExact)
        if let onJump {
            Menu {
                Group {
                    Button("Première page", systemImage: "backward.end") { onJump(.first) }.disabled(!menu.canGoFirst)
                    Button("Précédente", systemImage: "chevron.left") { onJump(.previous) }.disabled(!menu.canGoPrevious)
                    Button("Suivante", systemImage: "chevron.right") { onJump(.next) }.disabled(!menu.canGoNext)
                    Button("Dernière page", systemImage: "forward.end") { onJump(.last) }.disabled(!menu.canGoLast)
                    Button("\(PageEntryRule.title)…", systemImage: "number") {
                        entry = ""
                        isEntering = true
                    }
                    .disabled(!menu.canEnterPage)
                }
                .menuItemsInLabelColor()
            } label: {
                pill(menu)
            }
            .buttonStyle(.plain)
            .disabled(isLoading)
            .accessibilityHint("Ouvre le menu des pages")
            .alert(PageEntryRule.title, isPresented: $isEntering) {
                TextField(menu.entryRule.placeholder, text: $entry).keyboardType(.numberPad)
                Button("Annuler", role: .cancel) {}
                Button("Aller") { if let page = menu.page(fromEntry: entry) { onJump(.page(page)) } }
                    .disabled(!menu.canSubmit(entry: entry))
            } message: {
                Text(menu.entryMessage)
            }
        } else {
            pill(menu)
        }
    }

    private func pill(_ menu: PagerPageMenu) -> some View {
        PagerPillLabel(menu: menu, isLoading: isLoading, drawsGlass: drawsGlass)
            // The hit region is the frame around the visible capsule, so the capsule keeps hugging its text (#1155).
            .frame(minWidth: Self.hitSize, minHeight: Self.hitSize)
            .contentShape(.rect)
            .accessibilityLabel(
                isLoading ? "Chargement"
                    : menu.isExact ? "Page \(menu.current) sur \(menu.total)" : "Page \(menu.current), au moins \(menu.total) pages"
            )
    }
}

/// What the pill shows: the text or spinner in a glass capsule that hugs it (no capsule when the system bar draws one).
struct PagerPillLabel: View {
    let menu: PagerPageMenu
    var isLoading = false
    var drawsGlass = true

    var body: some View {
        Group {
            if isLoading { ProgressView().accessibilityLabel("Chargement") } else { Text(menu.label).monospacedDigit() }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .modifier(PagerPillGlass(isOn: drawsGlass))
    }
}

/// The pill's own glass capsule, or nothing when the system bar already draws one behind the item (#1155).
private struct PagerPillGlass: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn { content.glassEffect(.regular, in: .capsule) } else { content }
    }
}
