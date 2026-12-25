import HFRParsing
import SwiftUI

// Port of HFRswift/Swift/UserProfileView.swift (GAP-167: UserProfileView, UserProfileHeaderView, UserProfileQuickActionsView,
// UserProfileSectionView, UserProfileFieldRow, UserProfileSmiliesView, UserProfileActionsView) @ 2440d79 (the smileys' button @
// 87fe0d1c, #1704). Differences: images through the reader's cookie-less fetcher and image policy, not `AsyncImage`; the app's type scale.
// The cards, the three figures side by side, the fields' value on the right, the title « Profil » and « Fermer » are legacy's
// (`:518-567, 591-612, 636-690, 812-963` @ 87fe0d1c, #2056). No pull to refresh, as legacy (#1312): the toolbar's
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
                .navigationTitle("Profil")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    SheetCloseTextToolbarItem(placement: .topBarLeading) { dismiss() }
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
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ProfileHeader(profile: profile, fetcher: services.imageFetcher, model: model)
                    ForEach(profile.sections) { ProfileFieldsSection(section: $0, open: open) }
                    if !profile.personalSmilies.isEmpty {
                        ProfileSmileysSection(
                            smileys: profile.personalSmilies, fetcher: services.imageFetcher, generation: model.loadGeneration,
                            favorites: model.smileyFavorites
                        )
                    }
                    if !profile.actions.isEmpty { ProfileActionsSection(actions: profile.actions, open: open) }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 18)
            }
            .background(Color(uiColor: .systemGroupedBackground))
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

/// Avatar, pseudo, status, the three figures and the quick actions (`UserProfileHeaderView`, `UserProfileView.swift:636-690`).
private struct ProfileHeader: View {
    let profile: UserProfile
    let fetcher: ReaderImageFetcher
    let model: UserProfileModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                ProfileImage(
                    url: profile.avatarURL, fetcher: fetcher, placeholder: "person.crop.circle.fill", generation: model.loadGeneration
                )
                    .frame(width: 98, height: 70)
                    .background(Color.secondary.opacity(0.12))
                    .clipShape(.rect(cornerRadius: 12)) // an avatar clip, not a card (#693)
                    .profileHairline(radius: 12)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: profile.pseudo).scaledFont(.title2).fontWeight(.semibold).textSelection(.enabled)
                    if let status = profile.status {
                        Label { Text(verbatim: status) } icon: { Image(systemName: "person.text.rectangle") }
                            .scaledFont(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            // The buttons flip their label; VoiceOver hears the result as it does from the message menu's toast. On the header row
            // (always there, once): the feedback `Text` appears already holding the first sentence, which no change reports.
            .onChange(of: model.listFeedbackCount) {
                if let text = model.listFeedback { AccessibilityNotification.Announcement(text).post() }
            }
            if !profile.summary.isEmpty { ProfileFigures(items: profile.summary) }
            if ProfileQuickActions.hasActions(model) { ProfileQuickActions(model: model) }
            if model.offersSignInToBlock {
                Button { model.requestSignIn() } label: { Label(SignInToBlock.title, systemImage: "person.crop.circle.badge.plus") }
                    .accessibilityHint(SignInToBlock.hint)
            }
            if let feedback = model.listFeedback {
                Text(feedback).scaledFont(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .profileCard(radius: 18)
    }
}

/// The figures, three cards side by side: Messages, Arrivée, Dernier (`UserProfileView.swift:658-677` @ 87fe0d1c).
private struct ProfileFigures: View {
    let items: [UserProfileSummaryItem]

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: min(items.count, 3)), alignment: .leading, spacing: 10
        ) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Label(item.kind.shortTitle, systemImage: item.kind.symbol)
                        .scaledFont(.caption).foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(verbatim: item.value)
                        .scaledFont(.callout).fontWeight(.semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
                .padding(10)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 8))
                .accessibilityElement(children: .combine)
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

/// The member's personal smileys, a card each with its code and, for a logged-in account, legacy's « Favori » / « Retirer » button
/// (`UserProfileSmiliesView`, `UserProfileView.swift:812-897` @ 87fe0d1c).
private struct ProfileSmileysSection: View {
    let smileys: [UserProfileSmiley]
    let fetcher: ReaderImageFetcher
    let generation: Int
    let favorites: ProfileSmileyFavorites?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Smilies persos", systemImage: "face.smiling").scaledFont(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(smileys.count, format: .number).scaledFont(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 10)], spacing: 10) {
                ForEach(smileys) { smiley in
                    VStack(spacing: 8) {
                        ProfileImage(url: smiley.imageURL, fetcher: fetcher, placeholder: "photo", generation: generation)
                            .frame(height: 42)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                        Text(verbatim: smiley.code)
                            .scaledFont(.caption2).monospaced()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .textSelection(.enabled)
                        if let favorites { ProfileSmileyFavoriteButton(smiley: smiley, favorites: favorites) }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .profileCard(radius: 8)
                }
            }
        }
        .task(id: smileys) { await favorites?.refresh(smileys) }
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
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(verbatim: "\(title), \(smiley.code)"))
    }
}

/// The page's links (MP, all messages, transactions, configuration) as legacy's glass buttons, opened in a browser
/// (`UserProfileActionsView`, `UserProfileView.swift:787-810` @ 87fe0d1c).
private struct ProfileActionsSection: View {
    let actions: [UserProfileAction]
    let open: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Actions").scaledFont(.headline).accessibilityAddTraits(.isHeader)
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
        case .lastMessageDate: "Dernier"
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
