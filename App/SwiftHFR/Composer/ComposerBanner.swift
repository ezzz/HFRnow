import SwiftUI

/// A notice about the drafts' storage above the editor. A send's result is a toast (`ResultToast`, #2032).
struct ComposerBanner: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "externaldrive.badge.exclamationmark").foregroundStyle(.secondary).accessibilityHidden(true)
            Text(text).scaledFont(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .floatingCard()
        .padding(.horizontal)
        .padding(.top, 8)
    }
}
