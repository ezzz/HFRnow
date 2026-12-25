import HFRModels
import SwiftUI

// Port of HFRswift/Swift/Favorites.swift (`FavoritePostFilterProgressBanner`, :1215-1255, its run :985-1036) @ 87fe0d1c. Differences: the
// result line stays under VoiceOver, is announced and goes after 4 s otherwise, not legacy's 3 s timer (#1152); the banner is glass
// (GAP-221, GAP-226). The result opens as the topic's reader (`NavigationModel.openFiltered`, #2031).

/// Shows the progress banner and the failure alert of `model` over the list its run started from.
private struct FilteredPostsPresentation: ViewModifier {
    let model: FilteredPostsModel

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                if model.bannerText != nil {
                    FilteredPostsBanner(model: model).padding(.horizontal).padding(.bottom, 4)
                }
            }
            .alert(
                "Filtre impossible",
                isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.dismissError() } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.errorMessage ?? "Erreur inconnue.")
            }
    }
}

extension View {
    /// Adds the post filter's banner and error alert, driven by `model`.
    func filteredPosts(_ model: FilteredPostsModel) -> some View { modifier(FilteredPostsPresentation(model: model)) }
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
            Text(model.bannerText ?? "").font(.footnote).monospacedDigit()
                // The sentence of a batch that waits takes two lines in a list column.
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : model.statusMessage == nil ? 1 : 2)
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
