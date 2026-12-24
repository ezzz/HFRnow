import HFRParsing
import SwiftUI

// Port of HFRswift/Swift/UserProfileView.swift (UserProfileSectionView, UserProfileFieldRow) @ 87fe0d1c (#2056). Difference: the app's
// type scale.
/// One section of the page: its title over a card of fields (`UserProfileSectionView`, `UserProfileView.swift:899-924` @ 87fe0d1c).
struct ProfileFieldsSection: View {
    let section: UserProfileSection
    let open: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: section.title).scaledFont(.headline).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(section.fields.enumerated(), id: \.offset) { index, field in
                    ProfileFieldRow(field: field, open: open)
                    if index < section.fields.count - 1 { Divider().padding(.leading, 16) }
                }
            }
            .profileCard(radius: 12)
        }
    }
}

/// One field, its title on the left and its value on the right (`UserProfileFieldRow`, `UserProfileView.swift:926-963` @ 87fe0d1c); a
/// member's link opens in a browser.
private struct ProfileFieldRow: View {
    let field: UserProfileField
    let open: (URL) -> Void

    var body: some View {
        if let url = field.url {
            // The row itself is the button, labelled with its title and value, so VoiceOver activates the link directly.
            let value = field.value.isEmpty ? url.absoluteString : field.value
            Button { open(url) } label: {
                row {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: value).multilineTextAlignment(.leading)
                        Image(systemName: "arrow.up.forward").scaledFont(.caption2).fontWeight(.semibold).accessibilityHidden(true)
                    }
                    .foregroundStyle(.tint)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "\(field.title), \(value)"))
        } else {
            row {
                if field.isPlaceholder {
                    Text("Non renseigné").foregroundStyle(.tertiary)
                } else {
                    Text(verbatim: field.value).textSelection(.enabled)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func row<Value: View>(@ViewBuilder _ value: () -> Value) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: field.title)
                .scaledFont(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: 130, alignment: .leading)
            value().scaledFont(.body).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}

extension View {
    /// Legacy's card of the profile: the system's background and a hairline, rounded at `radius`.
    func profileCard(radius: CGFloat) -> some View {
        background(.background, in: .rect(cornerRadius: radius))
            .profileHairline(radius: radius)
    }

    /// Legacy's 1 pt border of the cards and of the avatar (`UserProfileView.swift:685-688, 772-775` @ 87fe0d1c).
    func profileHairline(radius: CGFloat) -> some View {
        overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(.quaternary, lineWidth: 1) }
    }
}
