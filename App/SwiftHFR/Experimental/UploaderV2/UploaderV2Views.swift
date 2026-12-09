import HFRModels
import SwiftUI

// New in SwiftHFR (#1754): legacy's panel has no retention choice nor lifetime (`AnswerView.swift:1801-2046` @ 87fe0d1c).
/// EXPERIMENTAL(uploaderV2, #1754): the retention choice of the upload section, in the style of « Dimension maximale » (a menu
/// picker; the slider variant is compared on the PR), with the warning when a limit is chosen.
struct UploaderV2RetentionPicker: View {
    @Binding var retention: RehostRetention

    var body: some View {
        Picker("Conservation", selection: $retention) {
            ForEach(RehostRetention.allCases) { Text($0.label).tag($0) }
        }
        .pickerStyle(.menu)
        if retention != .unlimited {
            Label(UploaderV2.retentionWarning, systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(.orange)
        }
    }
}

/// EXPERIMENTAL(uploaderV2, #1754): the lifetime line of a history row: the bar of remaining life (100 % → 0 %) on half the
/// width and « restant / durée » on the other half; « Sans limite » or « Expirée » alone otherwise. Refreshed every minute.
struct UploaderV2LifetimeLine: View {
    let image: RehostedImage

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let lifetime = image.lifetime(at: context.date)
            HStack(spacing: 8) {
                if case let .remaining(fraction, _, _, _, _) = lifetime {
                    UploaderV2LifetimeBar(fraction: fraction)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
                Text(lifetime.text)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(lifetime == .expired ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Self.accessibilityText(lifetime))
        }
    }

    /// VoiceOver reads the remaining time in words.
    static func accessibilityText(_ lifetime: RehostLifetime) -> String {
        switch lifetime {
        case .unlimited: "Conservation sans limite"
        case .expired: "Image expirée"
        case let .remaining(_, _, _, remaining, total): "Reste \(remaining) sur \(total)"
        }
    }
}

/// A capsule filled to `fraction` (1 = the whole life left).
private struct UploaderV2LifetimeBar: View {
    let fraction: Double

    var body: some View {
        Capsule()
            .fill(.quaternary)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(fraction > 0.1 ? AnyShapeStyle(.tint) : AnyShapeStyle(.orange))
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: 6)
    }
}
