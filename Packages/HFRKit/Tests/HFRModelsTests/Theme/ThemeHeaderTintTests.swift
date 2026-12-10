import Foundation
import Testing
@testable import HFRModels

@Suite struct ThemeHeaderTintTests {
    /// #1829: the reader's modern header tint is 1 % unless the theme file says otherwise (Swift: 3 %), and a percent.
    @Test func theReaderHeaderTintDefaultsToOnePercentAndSwiftTakesThree() throws {
        let files = try ThemeDefinitionTests.bundledFiles()
        let swift = try #require(files.first { $0.source == "swift.theme.json" })
        for file in files {
            let theme = try JSONDecoder().decode(ThemeDefinition.self, from: file.data)
            #expect(theme.readerHeaderTint == (theme.id == "swift" ? 3 : 1), "\(file.source)")
        }
        let text = try #require(String(data: swift.data, encoding: .utf8))
        let tooBig = Data(text.replacingOccurrences(of: "\"readerHeaderTint\": 3", with: "\"readerHeaderTint\": 101").utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ThemeDefinition.self, from: tooBig) }
    }
}
