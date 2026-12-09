import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1457 (A): every Réglages row with a trailing control and an ⓘ leaves the gap of Réglages › Expérimental between the
/// control and the ⓘ. Measured on the pixels of a hosted Form, not on the constants: the visible distance between the control's
/// last column of ink (the switch's track, the picker's chevrons) and the ⓘ's first one.
@MainActor
@Suite(.serialized)
struct SettingsInfoRowGapRenderedTests {
    /// The Expérimental composition frozen as it was when the operator chose it (2026-11-28): the control across the row (as
    /// Expérimental's switch is), then the ⓘ 12 pt after.
    private struct ReferenceRow<Control: View>: View {
        @ViewBuilder let control: () -> Control

        var body: some View {
            HStack(spacing: 12) {
                control().frame(maxWidth: .infinity, alignment: .leading)
                Button("Explication", systemImage: "info.circle") {}
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
        }
    }

    private static func general() -> GeneralSettingsModel { GeneralSettingsModel(store: InMemorySettingsStore()) }
    private static func topics() -> TopicsSettingsModel { TopicsSettingsModel(store: InMemorySettingsStore()) }

    /// What the pixels of a row show on the right half of the window.
    struct Measure {
        /// Between the control's last column of ink and the ⓘ's first, in points.
        let gap: CGFloat
        /// The ⓘ's last column of ink, in points from the window's leading edge.
        let infoTrailing: CGFloat
    }

    private func gap(of row: some View) async throws -> CGFloat { try await measure(row).gap }

    /// Hosts `row` alone in a light Form, renders it at 3x and measures the last two bands of ink on the right half of the
    /// window: the control's trailing edge and the ⓘ.
    private func measure(_ row: some View) async throws -> Measure {
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 200)
        let form = Form { row.listRowBackground(Color.white) }.scrollContentBackground(.hidden).background(Color.white)
            .environment(\.dynamicTypeSize, .large)
            .environment(\.textScale, .standard)
        window.rootViewController = UIHostingController(rootView: form)
        window.isHidden = false
        defer { window.isHidden = true }
        try? await Task.sleep(for: .milliseconds(600))
        window.layoutIfNeeded()
        let scale: CGFloat = 3
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        return try Self.trailingGap(in: try #require(image.cgImage), scale: scale)
    }

    /// The columns with ink (a non-white pixel) right of the window's middle, grouped in bands; the blank run before the last band.
    private static func trailingGap(in image: CGImage, scale: CGFloat) throws -> Measure {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        try #require(drawn, "no bitmap context")
        let inked = (width / 2..<width).filter { x in
            (0..<height).contains { y in
                let offset = (y * width + x) * 4
                return Int(pixels[offset]) + Int(pixels[offset + 1]) + Int(pixels[offset + 2]) < 3 * 245
            }
        }
        var bands: [ClosedRange<Int>] = []
        for x in inked {
            if let last = bands.last, last.upperBound == x - 1 {
                bands[bands.count - 1] = last.lowerBound...x
            } else {
                bands.append(x...x)
            }
        }
        try #require(bands.count >= 2, "found \(bands.count) band(s) of ink")
        let info = bands[bands.count - 1]
        let control = bands[bands.count - 2]
        return Measure(gap: CGFloat(info.lowerBound - control.upperBound - 1) / scale, infoTrailing: CGFloat(info.upperBound) / scale)
    }

    private func expectSameGap(_ shown: CGFloat, _ reference: CGFloat, _ row: String) {
        #expect(abs(shown - reference) <= 1, "\(row): \(shown) pt, Expérimental reference \(reference) pt")
    }

    @Test func theExperimentalRowSitsAtItsOwnReference() async throws {
        let settings = ExperimentalSettings(store: InMemorySettingsStore())
        let feature = ExperimentalFeature.allCases[0]
        let reference = try await gap(of: ReferenceRow { Toggle(feature.title, isOn: .constant(false)) })
        let shown = try await gap(of: ExperimentalFeatureRow(feature: feature, settings: settings))
        expectSameGap(shown, reference, "Expérimental")
    }

    @Test func theDefaultBrowserRowSitsAtTheExperimentalGap() async throws {
        let reference = try await gap(of: ReferenceRow { Toggle(DefaultBrowserMessages.title, isOn: .constant(false)) })
        let shown = try await gap(of: DefaultBrowserRow(general: Self.general()))
        expectSameGap(shown, reference, "Navigateur par défaut")
    }

    @Test func theAccountSyncRowSitsAtTheExperimentalGap() async throws {
        let reference = try await gap(of: ReferenceRow { Toggle(AccountSyncMessages.title, isOn: .constant(false)) })
        let shown = try await gap(of: AccountSyncRow(isOn: .constant(false)))
        expectSameGap(shown, reference, "Synchro iCloud")
    }

    @Test func theReplyButtonRowSitsAtTheExperimentalGap() async throws {
        let topics = Self.topics()
        let reference = try await gap(of: ReferenceRow {
            Picker("Bouton +", selection: .constant(topics.replyButton)) {
                ForEach(ReplyButtonBehavior.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        })
        let shown = try await gap(of: ReplyButtonRow(topics: topics))
        expectSameGap(shown, reference, "Bouton +")
    }

    @Test func theMinimumQuotesRowSitsAtTheExperimentalGap() async throws {
        let general = Self.general()
        let reference = try await gap(of: ReferenceRow {
            Picker("Minimum de citations", selection: .constant(general.filterMinimumQuotes)) {
                ForEach(general.filterMinimumQuoteOptions, id: \.self) { Text("\($0)").tag($0) }
            }
        })
        let shown = try await gap(of: FilterMinimumQuotesRow(general: general))
        expectSameGap(shown, reference, "Minimum de citations")
    }

    /// Every ⓘ sits in one trailing column, a picker's (« Bouton + » wraps its value on a 402 pt iPhone) like a switch's.
    @Test func everyInfoButtonSitsInTheSameTrailingColumn() async throws {
        let general = Self.general()
        let column = try await measure(DefaultBrowserRow(general: general)).infoTrailing
        let rows: [(String, AnyView)] = [
            ("Synchro iCloud", AnyView(AccountSyncRow(isOn: .constant(false)))),
            ("Bouton +", AnyView(ReplyButtonRow(topics: Self.topics()))),
            ("Minimum de citations", AnyView(FilterMinimumQuotesRow(general: general))),
            ("Expérimental", AnyView(ExperimentalFeatureRow(
                feature: ExperimentalFeature.allCases[0], settings: ExperimentalSettings(store: InMemorySettingsStore())
            )))
        ]
        for (name, row) in rows {
            let trailing = try await measure(row).infoTrailing
            #expect(abs(trailing - column) <= 1, "\(name): ⓘ ends at \(trailing) pt, Navigateur par défaut's at \(column) pt")
        }
    }
}
