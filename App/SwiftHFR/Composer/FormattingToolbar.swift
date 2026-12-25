import SwiftUI

/// Size of the bar's cells (#598): 48 pt (40 in the compact density, which no longer reaches the composer, #2053), times Dynamic Type
/// and the app's text scale
/// (LOT-169: the percentage multiplies the system size, so accessibility sizes still grow the bar).
struct ComposerBarMetrics: Equatable {
    let density: ListDensity
    let scale: TextScale
    /// The Dynamic Type factor (`@ScaledMetric` of 1 relative to the body style).
    var dynamicType: CGFloat = 1

    /// These metrics with the text size's growth (Dynamic Type times the app's text scale) held to at most `factor`.
    func capped(at factor: CGFloat) -> ComposerBarMetrics {
        var metrics = self
        metrics.dynamicType = min(dynamicType, factor / max(scale.factor, 0.01))
        return metrics
    }

    /// Height and minimum width of one cell.
    var cellSize: CGFloat { (density == .compact ? 40 : 48) * dynamicType * scale.factor }
    /// Diameter of a colour swatch: half the cell, as the legacy 24 pt in a 48 pt cell.
    var swatchSize: CGFloat { cellSize / 2 }
    /// Point size of a button's symbol.
    var glyphSize: CGFloat { cellSize * 0.4 }
    /// Point size of letters legacy draws at `legacy` points beside its 17 pt symbols (#2055).
    func letterSize(_ legacy: Double) -> CGFloat { glyphSize * legacy / 17 }
}

/// The glyph of a tag's button (legacy `formattingLabel(for:)`, `AnswerView.swift:1148-1180` @ 87fe0d1c, #2055): a bold G, an italic I,
/// an underlined S, IMG and CODE, a symbol for the others. The button carries the spoken name.
private struct BBCodeTagLabel: View {
    let tag: BBCodeTag
    let metrics: ComposerBarMetrics

    var body: some View {
        switch tag.glyph {
        case .letters(let letters, let size):
            Text(letters)
                .font(.system(size: metrics.letterSize(size), weight: weight))
                .italic(tag == .italic)
                .underline(tag == .underline)
        case .symbol(let name):
            Image(systemName: name)
        }
    }

    private var weight: Font.Weight {
        switch tag {
        case .bold: .bold
        case .img, .fixed: .semibold
        default: .regular
        }
    }
}

/// The BBCode buttons under the editor: tags, then the colour palette. Thin: every rule is in `ComposerFormattingModel`.
struct FormattingToolbar: View {
    let model: ComposerFormattingModel
    /// Called after a tap so the editor keeps focus (the keyboard stays up).
    let refocus: () -> Void
    @Environment(\.listDensity) private var density
    @Environment(\.textScale) private var scale
    @ScaledMetric(relativeTo: .body) private var dynamicType: CGFloat = 1

    private var metrics: ComposerBarMetrics { ComposerBarMetrics(density: density, scale: scale, dynamicType: dynamicType) }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                if model.isPaletteShown { palette } else { tags }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        // Legacy's glass capsule, as the control row's under it (`formattingBar`, `AnswerView.swift:1056-1062` @ 87fe0d1c, #545).
        .glassEffect(.regular, in: .capsule)
        // One container for VoiceOver ("Mise en forme"), its buttons inside (LOT-163).
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mise en forme")
    }

    @ViewBuilder
    private var tags: some View {
        ForEach(BBCodeTag.allCases, id: \.rawValue) { tag in
            button(tag.label) { model.tap(.bbCode(tag)) } content: { BBCodeTagLabel(tag: tag, metrics: metrics) }
        }
        button("Choisir une couleur") { model.isPaletteShown = true } content: { Image(systemName: "paintpalette") }
        // Legacy's edit-menu item (`AnswerView.swift:3343-3362` @ 87fe0d1c) as a button: `TextEditor` has no hook for the menu (#1707).
        button("Fractionner la citation", enabled: model.canSplitQuote) { model.splitQuoteAtCaret() } content: {
            Image(systemName: "scissors")
        }
    }

    @ViewBuilder
    private var palette: some View {
        button("Retour aux styles") { model.isPaletteShown = false } content: { Image(systemName: "chevron.left") }
        ForEach(ReplyTextColor.palette) { color in
            button("Couleur \(color.name)") { model.tap(.color(color)) } content: {
                Circle()
                    .fill(Self.swiftUIColor(hex: color.hex))
                    .overlay { Circle().stroke(Color.primary.opacity(0.4), lineWidth: 1) }
                    .frame(width: metrics.swatchSize, height: metrics.swatchSize)
            }
        }
    }

    private func button<Content: View>(
        _ label: String, enabled: Bool = true, action: @escaping () -> Void, @ViewBuilder content: () -> Content
    ) -> some View {
        let cell = ComposerControlRow.hitCell(metrics.cellSize)
        return Button {
            action()
            refocus()
        } label: {
            content()
                .font(.system(size: metrics.glyphSize, weight: .medium))
                // 44 pt hit cells at least, as the control row's (#1156).
                .frame(minWidth: cell, minHeight: cell).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!model.isEnabled || !enabled)
        .opacity(model.isEnabled && enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    private static func swiftUIColor(hex: String) -> Color {
        let value = Int(hex, radix: 16) ?? 0
        return Color(red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255, blue: Double(value & 0xff) / 255)
    }
}
