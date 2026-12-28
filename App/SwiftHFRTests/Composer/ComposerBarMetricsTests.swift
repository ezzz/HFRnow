@testable import SwiftHFR
import Testing

/// The composer bar's cell size: Dynamic Type × text scale (#598).
struct ComposerBarMetricsTests {
    @Test(arguments: [(100, 48.0), (70, 33.6), (130, 62.4)])
    func cellFollowsTheTextScale(percent: Int, expected: Double) {
        let metrics = ComposerBarMetrics(scale: TextScale(percent: percent))
        #expect(abs(Double(metrics.cellSize) - expected) < 0.001)
        #expect(abs(Double(metrics.swatchSize) - expected / 2) < 0.001)
    }

    @Test(arguments: [(100, 2.0, 96.0), (130, 2.0, 124.8), (70, 0.9, 30.24)])
    func cellGrowsWithDynamicType(percent: Int, dynamicType: Double, expected: Double) {
        let metrics = ComposerBarMetrics(scale: TextScale(percent: percent), dynamicType: dynamicType)
        #expect(abs(Double(metrics.cellSize) - expected) < 0.001)
        #expect(abs(Double(metrics.glyphSize) - expected * 0.4) < 0.001)
        #expect(abs(Double(metrics.swatchSize) - expected / 2) < 0.001)
    }
}
