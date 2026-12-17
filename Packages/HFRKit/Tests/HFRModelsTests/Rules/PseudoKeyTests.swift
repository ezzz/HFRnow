// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Testing
@testable import HFRModels

@Suite struct PseudoKeyTests {
    @Test(arguments: [
        ("Marc", "marc"),
        ("MARC", "marc"),
        ("Ma\u{200B}rc", "marc"),
        ("\u{200B}Marc\u{200B}", "marc"),
        ("\u{FEFF}Marc", "marc"),
        ("Ma\u{2060}rc", "marc"),
        ("Ma\u{00AD}rc", "marc"),
        ("  Marc \n", "marc"),
        ("Élodie", "élodie")
    ])
    func comparisonKey(pseudo: String, key: String) {
        #expect(PseudoKey.comparisonKey(pseudo) == key)
    }

    @Test func diacriticsStaySignificantAndCompositionDoesNot() {
        #expect(PseudoKey.comparisonKey("Élodie") != PseudoKey.comparisonKey("Elodie"))
        #expect(PseudoKey.comparisonKey("E\u{0301}lodie") == PseudoKey.comparisonKey("\u{00C9}lodie"))
    }

    @Test func cleanedKeepsCase() {
        #expect(PseudoKey.cleaned(" Ma\u{200B}Rc\u{FEFF} ") == "MaRc")
    }

    /// The reader (`PseudoNormalizer`) and the filtered-posts search (`HFRText`) used to disagree on a Cf character other
    /// than U+200B; both now read the one rule (#1552).
    @Test func everyFormatCharacterIsDropped() {
        #expect(PseudoKey.comparisonKey("user\u{FEFF}1") == "user1")
        #expect(PseudoKey.comparisonKey("user\u{2060}1") == PseudoKey.comparisonKey("USER1"))
    }
}
