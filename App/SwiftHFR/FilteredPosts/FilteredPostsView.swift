import HFRModels
import SwiftUI
import UIKit

// Port of HFRswift/Swift/Favorites.swift (FavoritePostFilterProgressBanner, FavoritePostFilterNavigationTarget) and of
// HFRswift/Swift/MessagesView.swift (the filter mode: subtitle, "Résultats suivants" bottom bar) @ 2440d79.
// Differences: the filtered posts open in a sheet over the list or the reader, not pushed on the list's stack (the entry
// points are two, and a sheet works in every layout); "Résultats suivants" can be cancelled and says what it reads; a topic link,
// « Voir dans le sujet non filtré » included (#1701), opens a reader above the posts in the same sheet, a profile link the
// browser; the result line stays under VoiceOver, is
// announced and goes after 4 s otherwise, not legacy's 3 s timer (#1152, `Favorites.swift:1054-1063` @ 87fe0d1c).
// LOT-185: "Résultats suivants" is a `safeAreaBar` with `.glassProminent`, not legacy's `.bottomBar` toolbar item (it holds a
// state line, a hint and Cancel); the banner is glass; GAP-221, GAP-226.

/// Shows the progress banner, the filtered posts sheet and the failure alert of `model` over its content.
private struct FilteredPostsPresentation: ViewModifier {
    @Bindable var model: FilteredPostsModel
    let reader: ReaderServices
    let composer: ComposerServices?

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                // With the sheet open the banner lives in the sheet.
                if model.result == nil, model.bannerText != nil {
                    FilteredPostsBanner(model: model).padding(.horizontal).padding(.bottom, 4)
                }
            }
            .sheet(isPresented: Binding(get: { model.result != nil }, set: { if !$0 { model.closeResult() } })) {
                ThemedNavigationStack { FilteredPostsView(model: model, services: reader, composer: composer) }
            }
            // With the sheet open the alert is presented by the sheet's content (a view cannot present both).
            .filteredPostsAlert(model, shown: model.result == nil)
    }
}

extension View {
    /// The "Filtre impossible" alert of `model`, when `shown`.
    fileprivate func filteredPostsAlert(_ model: FilteredPostsModel, shown: Bool) -> some View {
        alert(
            "Filtre impossible",
            isPresented: Binding(get: { shown && model.errorMessage != nil }, set: { if !$0 { model.dismissError() } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "Erreur inconnue.")
        }
    }

    /// Adds the post filter's banner, result sheet and error alert, driven by `model`; `reader` and `composer` serve the readers its
    /// links open.
    func filteredPosts(_ model: FilteredPostsModel, reader: ReaderServices, composer: ComposerServices?) -> some View {
        modifier(FilteredPostsPresentation(model: model, reader: reader, composer: composer))
    }
}

private extension View {
    /// A bordered glass capsule, not the text box of a plain button (#1152; legacy `Favorites.swift:1215-1255`).
    func bannerButton() -> some View {
        buttonStyle(.glass)
            .controlSize(.small)
            .font(.footnote.weight(.semibold))
    }
}

/// "N posts | page X/Y" with a cancel button while a run reads pages, or an information with "OK" (legacy
/// `FavoritePostFilterProgressBanner`, `Favorites.swift:1099-1135`).
struct FilteredPostsBanner: View {
    let model: FilteredPostsModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 10) {
            if model.statusMessage == nil {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "info.circle").font(.footnote).foregroundStyle(.secondary)
            }
            Text(model.bannerText ?? "").font(.footnote).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1).monospacedDigit()
            Spacer(minLength: 8)
            if model.statusMessage == nil {
                Button("Annuler") { model.cancel() }.bannerButton()
            } else {
                Button("OK") { model.dismissStatus() }.bannerButton()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .rect(cornerRadius: 10))
        .glassShadow(radius: 12)
        .accessibilityElement(children: .combine)
        // The information goes by itself on the model's timer, never under VoiceOver (#1152; legacy hid it after 3 s).
    }
}

/// The kept posts of one batch, read-only, with "Résultats suivants" at the bottom. Each post has the reader's report and block
/// entries (LOT-159, `FilteredPostsMenuModel`).
struct FilteredPostsView: View {
    let model: FilteredPostsModel
    let services: ReaderServices
    /// The current account's composer, for a reader a link opens; nil when logged out.
    var composer: ComposerServices?
    @State private var controller: ReaderWebController?
    @State private var document: ReaderDocument?
    @State private var readyToken: Int?
    /// The web view could not show the document (issue #566): a retry replaces the spinner.
    @State private var failed = false
    @State private var nextToken = 0
    @State private var external: ExternalLink?
    /// The open image viewer (LOT-109): the shared `reader.js` swallows a picture's tap, so this reader must open it.
    @State private var viewer: ImageViewerModel?
    /// The message and author menus (LOT-159).
    @State private var menus: FilteredPostsMenuModel?
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            if let controller {
                // The reader's owner of the bars' insets (#1534, #641, #852): the banner and the « next batch » bar are counted.
                ReaderUnderBars { obscured in
                    ReaderWebView(controller: controller, document: document, scrollRequest: nil, obscured: obscured)
                }
                .opacity(readyToken == nil ? 0 : 1)
                .accessibilityHidden(readyToken == nil)
            }
            if readyToken == nil {
                if failed {
                    ContentUnavailableView {
                        Label("Affichage impossible", systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("Réessayer") { show(model.result) }
                    }
                } else {
                    ProgressView()
                }
            }
        }
        .modifier(ReaderSideColumnBackground()) // the bars' side column takes the page's background (#1808)
        .navigationTitle(model.title)
        .navigationSubtitle(model.result?.subtitle ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            SheetCloseToolbarItem { model.closeResult() }
        }
        .safeAreaBar(edge: .top) {
            if model.bannerText != nil { FilteredPostsBanner(model: model).padding(.horizontal).padding(.top, 4) }
        }
        .safeAreaBar(edge: .bottom) {
            if let result = model.result { NextBatchBar(model: model, result: result) }
        }
        .filteredPostsAlert(model, shown: model.result != nil)
        .overlay(alignment: .bottom) { if let menus { ReaderMenuFeedbackBanner(model: menus) } }
        .onChange(of: menus?.menuFeedbackSerial) { ReaderAccessibility.announce(menus?.menuFeedback) }
        .modifier(AuthorActionSheetFlow(
            menu: menus?.authorSheet, fetcher: services.imageFetcher, close: { menus?.authorSheet = nil },
            perform: { action, menu in await menus?.perform(action, in: menu) }))
        .modifier(ReaderAlertFlow(alerts: menus?.alerts))
        // A blocked or allowed author: the batch is built again with the lists as they are now, where it was scrolled to. The
        // first value (the menus made with the first document) is no change.
        .onChange(of: menus?.listsRevision) { old, _ in if old != nil { rebuild(model.result) } }
        .signInToBlockSheet(isPresented: Binding(get: { menus?.wantsSignIn ?? false }, set: { menus?.wantsSignIn = $0 }))
        .webLinkOpener($external)
        .navigationDestination(item: LinkedReader.binding(of: model)) { linked in
            TopicReaderView(model: linked.model, services: services, composer: composer)
        }
        .fullScreenCover(item: $viewer) { ImageViewerView(model: $0) }
        .onAppear(perform: makeController)
        // A screen that comes back hands the document again: its load may have been stopped before it was ready (issue #566).
        .onAppear {
            controller?.resume()
            controller?.show(document)
        }
        // Only a new page of posts reloads the document: marking the topic finished keeps the scroll position, and so does coming back
        // from a linked reader, should `initial` run again then (#1701).
        .onChange(of: model.result?.page, initial: true) { _, _ in
            guard let result = model.result, !(menus?.hasDrawn(result) ?? false) else { return }
            show(result)
        }
        .onDisappear {
            // The viewer or a linked reader covers this screen: the page stays as it is, or its pending pictures would turn into links.
            guard viewer == nil, model.linkedReader == nil else { return }
            controller?.stopLoading()
        }
    }

    private func show(_ result: FilteredPostsResult?) {
        guard let result else { return }
        nextToken += 1
        readyToken = nil
        failed = false
        document = menuModel().document(for: result, token: nextToken, keepsScrollPosition: false)
    }

    /// The batch on screen built again (a list change): the web view stays shown and keeps its position, as the reader's.
    private func rebuild(_ result: FilteredPostsResult?) {
        guard let result, readyToken != nil else { return show(result) }
        nextToken += 1
        document = menuModel().document(for: result, token: nextToken, keepsScrollPosition: true)
    }

    /// The menus, made by whichever comes first of the controller and the first document (both need them).
    private func menuModel() -> FilteredPostsMenuModel {
        if let menus { return menus }
        let openURL = self.openURL
        let made = FilteredPostsMenuModel(services: services, openMail: { openURL($0) })
        menus = made
        return made
    }

    private func makeController() {
        guard controller == nil else { return }
        let menus = menuModel()
        let controller = ReaderWebController(
            imageFetcher: services.imageFetcher, autoLoadsThirdPartyImages: services.settings.autoLoadsThirdPartyImages
        )
        controller.events = ReaderWebController.Events(
            ready: { token in if token == document?.token { readyToken = token } },
            // A shown page whose reload after a crash failed twice is blank again: the retry replaces it (#566).
            failed: { token in
                guard token == document?.token else { return }
                readyToken = nil
                failed = true
            },
            link: { url in
                guard !model.follow(link: url) else { return }
                WebLinkAction(url: url, defaultBrowser: services.settings.opensLinksInDefaultBrowser())
                    .open(in: $external, openURL: openURL)
            },
            menu: { [weak controller, weak menus] post, source, anchor, token in
                guard token == document?.token, let result = model.result, let controller, let menus,
                      let menu = menus.menu(post: post, source: source, anchor: anchor, in: result) else { return }
                if source == .avatar { return menus.authorSheet = menu }
                controller.messageMenu.present(
                    menu, topInset: controller.obscuredInsets.top,
                    pick: { action in Task { await menus.perform(action, in: menu) } }, closed: {}
                )
            },
            image: { image, _ in
                viewer = ImageViewerModel(image: image, services: .live(fetcher: services.imageFetcher))
            },
            // The image link's « Lien copié » and photo notices, as the reader shows them (#1547).
            notice: { [weak menus] in menus?.showMenuFeedback($0) }
        )
        menus.share = { [weak controller] in controller?.share($0) }
        self.controller = controller
    }
}

/// "Résultats suivants": says what it reads, and can be cancelled while it runs (the batch shown stays).
private struct NextBatchBar: View {
    let model: FilteredPostsModel
    let result: FilteredPostsResult

    var body: some View {
        VStack(spacing: 6) {
            if model.isAdvancing {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Filtrage des pages suivantes…").font(.footnote)
                    Spacer()
                    Button("Annuler") { model.cancel() }
                }
            } else if result.isFinished {
                Text("Fin du sujet : plus aucun post à afficher.").font(.footnote).foregroundStyle(.secondary)
            } else {
                Button { model.showNextBatch() } label: {
                    Label("Résultats suivants", systemImage: "arrow.forward").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                if let hint = model.nextBatchHint {
                    Text(hint).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}
