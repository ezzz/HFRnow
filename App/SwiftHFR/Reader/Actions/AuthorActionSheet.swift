import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (`MessageAvatarActionSheetView`, :6321-6407, its avatar :6409-6452, its presentation and
// `dismissAvatarActionSheet(then:)`, :4415-4490, :5760-5779) @ 87fe0d1c. Differences: the close button is the app's shared one
// (`SheetCloseToolbarItem`, #1150); logged out, « Connectez-vous pour bloquer » stands for « Blacklist » (LP-137, kept by the
// operator). GAP-064, #2029.
/// The sheet of an author whose message has no profile link: the avatar, then MP, Whitelist and Blacklist.
struct AuthorActionSheet: View {
    let menu: MessageMenu
    let fetcher: ReaderImageFetcher
    /// Runs the picked action: the sheet closes first.
    let pick: @MainActor (MessageMenuAction) -> Void
    @Environment(\.dismiss) private var dismiss

    /// The entries in the sheet's order, which is not the menu's: Whitelist comes before Blacklist (:6358-6393).
    static func ordered(_ entries: [MessageMenuAction]) -> [MessageMenuAction] {
        let order: [MessageMenuAction.Kind] = [.profile, .privateMessage, .allowlist, .blocklist, .signInToBlock]
        return order.compactMap { kind in entries.first { $0.kind == kind } }
    }

    /// The sheet's title: the author's pseudo, « Auteur » without one.
    static func title(for author: String) -> String {
        let trimmed = author.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Auteur" : trimmed
    }

    var body: some View {
        ThemedNavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ProfileImage(
                        url: menu.context.avatarURL, fetcher: fetcher, placeholder: "person.crop.circle.fill", generation: 0
                    )
                    .frame(maxWidth: .infinity, maxHeight: 96)
                    .frame(maxWidth: .infinity, minHeight: 124, maxHeight: 124)
                    .background(Color.secondary.opacity(0.12), in: .rect(cornerRadius: 14))
                    .padding(.horizontal, 34)
                    .accessibilityHidden(true)
                    ForEach(Self.ordered(menu.entries), id: \.kind) { action in
                        AuthorActionButton(action: action) { pick(action) }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle(Self.title(for: menu.context.author))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SheetCloseToolbarItem { dismiss() } }
        }
        .presentationDetents([.medium])
    }
}

/// One full-width glass button of the sheet: « Blacklist » is destructive, « Profil » the prominent one.
private struct AuthorActionButton: View {
    let action: MessageMenuAction
    let run: () -> Void

    var body: some View {
        let button = Button(role: action.kind == .blocklist ? .destructive : nil, action: run) {
            Label(action.title, systemImage: action.systemImageName).frame(maxWidth: .infinity)
        }
        if action.kind == .profile {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.glass)
        }
    }
}

/// Shows `menu`, the author menu a tap opened, as legacy's sheet. The picked action runs once the sheet is gone: an MP composer cannot
/// open while it closes.
struct AuthorActionSheetFlow: ViewModifier {
    /// The author menu to show; nil when none.
    let menu: MessageMenu?
    let fetcher: ReaderImageFetcher
    /// Forgets the menu: the sheet closes.
    let close: @MainActor () -> Void
    let perform: @MainActor (MessageMenuAction, MessageMenu) async -> Void
    @State private var picked: Picked?

    private struct Picked {
        let action: MessageMenuAction
        let menu: MessageMenu
    }

    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { menu }, set: { if $0 == nil { close() } }), onDismiss: runPicked) { menu in
            AuthorActionSheet(menu: menu, fetcher: fetcher) { action in
                picked = Picked(action: action, menu: menu)
                close()
            }
        }
    }

    private func runPicked() {
        guard let picked else { return }
        self.picked = nil
        Task { await perform(picked.action, picked.menu) }
    }
}

extension TopicReaderModel {
    /// The author menu on screen, shown as a sheet; the message menu is the callout (`ReaderWebController.showMessageMenu`).
    var authorSheet: MessageMenu? { presentedMenu.flatMap { $0.source == .avatar ? $0 : nil } }
}
