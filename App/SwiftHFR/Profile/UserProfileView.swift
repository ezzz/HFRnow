import HFRParsing
import SwiftUI

// Port of HFRswift/Swift/UserProfileView.swift (GAP-167: UserProfileView, UserProfileHeaderView, UserProfileQuickActionsView,
// UserProfileSectionView, UserProfileFieldRow, UserProfileSmiliesView, UserProfileActionsView) @ 2440d79 (the smileys' button @
// 87fe0d1c, #1704). Differences: images through the reader's cookie-less fetcher and image policy, not `AsyncImage`; a list instead
// of cards (LOT-116 spec); the list look of every list (`listLook`, #1107); no pull to refresh, as legacy (#1312): the toolbar's
// « Actualiser » reloads, like legacy's button. #1309: « Chargement du profil... » and « Profil indisponible » with « Réessayer » are
// legacy's (`UserProfileView.swift:520-529`, `:569-590` @ 87fe0d1c); a failed reload keeps the profile and says nothing, as legacy
// (`:521-522`). The quick actions and the « Actions » are legacy's glass buttons (`:692-741`, `:787-810`), on its sheet background (#545).
/// A member's public profile in a sheet (LOT-116): header (avatar, pseudo, status, figures), the page's sections, personal
/// smileys and the page's link rows. Every text the member wrote is shown verbatim, never read as Markdown or HTML.
struct UserProfileView: View {
    let model: UserProfileModel
    let services: ReaderServices
    @State private var external: ExternalLink?
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ThemedNavigationStack {
            content
                .navigationTitle(model.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    SheetCloseToolbarItem { dismiss() }
                    ToolbarItem(placement: .primaryAction) {
                        Button { Task { await model.reload() } } label: { Label("Actualiser", systemImage: "arrow.clockwise") }
                            .disabled(model.isLoading)
                    }
                }
                .task { await model.onAppear() }
                // A blocklist toggle here can find the storage missing or unreadable (LOT-131): the sheet covers the root's alerts.
                .mpStorageAlerts()
                .signInToBlockSheet(isPresented: Bindable(model).wantsSignIn)
                .webLinkOpener($external)
        }
        .glassSheetBackground()
    }

    @ViewBuilder private var content: some View {
        if let profile = model.profile {
            List {
                // #1107: every row of the list takes its look, once for the whole content.
                Group {
                    ProfileHeaderSection(profile: profile, fetcher: services.imageFetcher, model: model).densityRowMargin()
                    ForEach(profile.sections) { section in
                        ThemedSection {
                            ForEach(section.fields) { field in ProfileFieldRow(field: field, open: open).densityRowMargin() }
                        } header: {
                            Text(section.title).densityHeaderMargin()
                        }
                    }
                    if !profile.personalSmilies.isEmpty {
                        ProfileSmileysSection(
                            smileys: profile.personalSmilies, fetcher: services.imageFetcher, generation: model.loadGeneration,
                            favorites: model.smileyFavorites
                        )
                        .densityRowMargin()
                    }
                    if !profile.actions.isEmpty {
                        ThemedSection {
                            ProfileActionsGrid(actions: profile.actions, open: open).densityRowMargin()
                        } header: {
                            Text("Actions").densityHeaderMargin()
                        }
                    }
                }
                .listLookRows()
            }
            .scrollContentBackground(.hidden) // the sheet's material shows behind the cards
            .listLook()
        } else {
            ScreenStateView(
                state: ScreenLoadState(error: model.error, isLoading: model.isLoading || model.error == nil), style: .profile,
                retry: model.reload
            )
        }
    }

    private func open(_ url: URL) {
        model.action(forLink: url, defaultBrowser: services.settings.opensLinksInDefaultBrowser())
            .open(in: $external, openURL: openURL)
    }
}

/// Avatar, pseudo, status, the three figures and the quick actions.
private struct ProfileHeaderSection: View {
    let profile: UserProfile
    let fetcher: ReaderImageFetcher
    let model: UserProfileModel

    var body: some View {
        Section {
            HStack(spacing: 16) {
                ProfileImage(
                    url: profile.avatarURL, fetcher: fetcher, placeholder: "person.crop.circle.fill", generation: model.loadGeneration
                )
                    .frame(width: 98, height: 70)
                    .clipShape(.rect(cornerRadius: 12)) // an avatar clip, not a card (#693)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: profile.pseudo).scaledFont(.title2).bold().textSelection(.enabled)
                    if let status = profile.status {
                        Label { Text(verbatim: status) } icon: { Image(systemName: "person.text.rectangle") }
                            .scaledFont(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            // The buttons flip their label; VoiceOver hears the result as it does from the message menu's toast. On the header row
            // (always there, once): the feedback `Text` appears already holding the first sentence, which no change reports.
            .onChange(of: model.listFeedbackCount) {
                if let text = model.listFeedback { AccessibilityNotification.Announcement(text).post() }
            }
            ForEach(profile.summary) { item in
                LabeledContent {
                    Text(verbatim: item.value).textSelection(.enabled)
                } label: {
                    Label(item.kind.shortTitle, systemImage: item.kind.symbol)
                }
                .scaledFont(.body)
            }
            if ProfileQuickActions.hasActions(model) { ProfileQuickActions(model: model) }
            if model.offersSignInToBlock {
                Button { model.requestSignIn() } label: { Label(SignInToBlock.title, systemImage: "person.crop.circle.badge.plus") }
                    .accessibilityHint(SignInToBlock.hint)
            }
            if let feedback = model.listFeedback {
                Text(feedback).scaledFont(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

/// Legacy's row of glass buttons, « MP », « Ajouter WL », « Ajouter BL » (`UserProfileQuickActionsView`, `UserProfileView.swift:692-741`
/// @ 87fe0d1c). VoiceOver hears the lists' names in full.
private struct ProfileQuickActions: View {
    let model: UserProfileModel

    static func hasActions(_ model: UserProfileModel) -> Bool {
        model.privateMessageRecipient != nil || model.offers(.allowlist) || model.offers(.blocklist)
    }

    var body: some View {
        HStack(spacing: 10) {
            if let recipient = model.privateMessageRecipient {
                button("MP", symbol: "message") { model.writePrivateMessage() }
                    .accessibilityHint("Message privé à \(recipient)")
            }
            if model.offers(.allowlist) {
                button(model.isAllowed ? "Retirer WL" : "Ajouter WL", symbol: model.isAllowed ? "heart.slash" : "heart") {
                    Task { await model.toggle(.allowlist) }
                }
                .accessibilityLabel(model.isAllowed ? "Retirer de la love list" : "Ajouter à la love list")
            }
            if model.offers(.blocklist) {
                button(
                    model.isBlocked ? "Retirer BL" : "Ajouter BL", symbol: model.isBlocked ? "hand.raised.slash" : "hand.raised",
                    role: model.isBlocked ? nil : .destructive
                ) {
                    Task { await model.toggle(.blocklist) }
                }
                .accessibilityLabel(model.isBlocked ? "Retirer de la liste noire" : "Ajouter à la liste noire")
            }
        }
    }

    private func button(
        _ title: String, symbol: String, role: ButtonRole? = nil, action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            Label(title, systemImage: symbol)
                .scaledFont(.caption).fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
                .frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(.glass)
    }
}

/// One labelled field; a member's link opens in a browser.
private struct ProfileFieldRow: View {
    let field: UserProfileField
    let open: (URL) -> Void

    var body: some View {
        if let url = field.url {
            // The row itself is the button, labelled with its title and value, so VoiceOver activates the link directly.
            let value = field.value.isEmpty ? url.absoluteString : field.value
            Button { open(url) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: field.title).scaledFont(.subheadline).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: value).multilineTextAlignment(.leading)
                        Image(systemName: "arrow.up.forward").scaledFont(.caption2).accessibilityHidden(true)
                    }
                    .foregroundStyle(.tint)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .scaledFont(.body)
            .accessibilityLabel(Text(verbatim: "\(field.title), \(value)"))
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: field.title).scaledFont(.subheadline).foregroundStyle(.secondary)
                if field.isPlaceholder {
                    Text("Non renseigné").foregroundStyle(.tertiary)
                } else {
                    Text(verbatim: field.value).textSelection(.enabled)
                }
            }
            .scaledFont(.body)
            .accessibilityElement(children: .combine)
        }
    }
}

/// The member's personal smileys with their codes and, for a logged-in account, legacy's « Favori » / « Retirer » button.
private struct ProfileSmileysSection: View {
    let smileys: [UserProfileSmiley]
    let fetcher: ReaderImageFetcher
    let generation: Int
    let favorites: ProfileSmileyFavorites?

    var body: some View {
        ThemedSection {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 10)], spacing: 10) {
                ForEach(smileys) { smiley in
                    VStack(spacing: 8) {
                        ProfileImage(url: smiley.imageURL, fetcher: fetcher, placeholder: "photo", generation: generation)
                            .frame(height: 42)
                            .accessibilityHidden(true)
                        Text(verbatim: smiley.code)
                            .scaledFont(.caption2).monospaced().multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        if let favorites { ProfileSmileyFavoriteButton(smiley: smiley, favorites: favorites) }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
            }
            .task(id: smileys) { await favorites?.refresh(smileys) }
        } header: {
            Text("Smilies persos (\(smileys.count))")
        }
    }
}

/// « Favori » or « Retirer » under a smiley (legacy `UserProfileView.swift:854-861` @ 87fe0d1c).
private struct ProfileSmileyFavoriteButton: View {
    let smiley: UserProfileSmiley
    let favorites: ProfileSmileyFavorites

    var body: some View {
        let title = favorites.title(for: smiley)
        Button { Task { await favorites.toggle(smiley) } } label: {
            Label(title, systemImage: favorites.symbol(for: smiley)).scaledFont(.caption2).fontWeight(.semibold)
        }
        // Each button of the grid keeps its own tap: a list row would take them all.
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(verbatim: "\(title), \(smiley.code)"))
    }
}

/// The page's links (MP, all messages, transactions, configuration) as legacy's glass buttons, opened in a browser
/// (`UserProfileActionsView`, `UserProfileView.swift:787-810` @ 87fe0d1c).
private struct ProfileActionsGrid: View {
    let actions: [UserProfileAction]
    let open: (URL) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
            ForEach(actions) { action in
                Button { open(action.url) } label: {
                    Label { Text(verbatim: action.title) } icon: { Image(systemName: action.kind.symbol) }
                        .scaledFont(.callout).fontWeight(.semibold)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.glass)
            }
        }
    }
}

/// An image of the profile (avatar, smiley) through the reader's cookie-less fetcher: forum hosts only, no third party
/// (LOT-071 policy); the placeholder stays when the policy refuses it or the download fails. Also the avatar of `AuthorActionSheet`.
struct ProfileImage: View {
    let url: URL?
    let fetcher: ReaderImageFetcher
    let placeholder: String
    /// `UserProfileModel.loadGeneration`: part of the task identity, so a reload retries an image that failed.
    let generation: Int
    @State private var state = ProfileImageState<UIImage>()

    var body: some View {
        Group {
            if let image = state.image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: placeholder).resizable().scaledToFit().foregroundStyle(.secondary).padding(8)
            }
        }
        .task(id: ImageTaskID(url: url, generation: generation)) {
            guard state.begin(url: url), let url else { return }
            let loaded = await Self.load(url, fetcher: fetcher)
            state.finish(url: url, loaded: loaded, cancelled: Task.isCancelled)
        }
    }

    private struct ImageTaskID: Equatable {
        let url: URL?
        let generation: Int
    }

    private static func load(_ url: URL, fetcher: ReaderImageFetcher) async -> UIImage? {
        guard let data = try? await fetcher.image(at: url, allowsThirdParty: false).data else { return nil }
        return await Task.detached { UIImage(data: data) }.value
    }
}

extension UserProfileSummaryItem.Kind {
    /// Short label of a figure (legacy `UserProfileSummaryItem` titles: Messages, Arrivée, Dernier).
    var shortTitle: String {
        switch self {
        case .messageCount: "Messages"
        case .joinDate: "Arrivée"
        case .lastMessageDate: "Dernier message"
        }
    }

    /// SF Symbol of a figure (legacy `text.bubble`, `calendar`, `clock`).
    var symbol: String {
        switch self {
        case .messageCount: "text.bubble"
        case .joinDate: "calendar"
        case .lastMessageDate: "clock"
        }
    }
}

extension UserProfileAction.Kind {
    /// SF Symbol of a link row (legacy `UserProfileAction.systemImage`).
    var symbol: String {
        switch self {
        case .privateMessage: "message"
        case .allMessages: "text.bubble"
        case .addContact: "person.badge.plus"
        case .transaction: "arrow.left.arrow.right"
        case .configuration: "desktopcomputer"
        case .link: "link"
        }
    }
}
