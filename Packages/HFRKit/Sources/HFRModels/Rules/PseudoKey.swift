// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// The one rule by which two pseudos are the same member, for every module (#1552; LOT-072 wrote it in `HFRStorage`, where
/// `HFRParsing` could not reach it).
///
/// The comparison form has every Unicode format character removed (category Cf: U+200B, which HFR inserts into long pseudos,
/// U+FEFF and U+2060, which copy-paste and some keyboards insert, a soft hyphen), surrounding white space trimmed, then
/// lower-cased. `String` equality is canonical, so a composed and a decomposed accent are equal; diacritics stay significant
/// (`Élodie` is not `Elodie`). Legacy `findIndexFor:` (`BlackList.m:130-143`) removed U+200B only and lower-cased.
///
/// Not a stored key: an account's lists and drafts are keyed by the frozen account key (`AccountKey`, ADR 0013 §7), and the
/// avatar cache file name keeps its own spelling (a name already on disk must stay found).
public enum PseudoKey {
    /// The pseudo without format characters and surrounding white space; case kept.
    public static func cleaned(_ pseudo: String) -> String {
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: pseudo.unicodeScalars.filter { $0.properties.generalCategory != .format })
        return String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The key two pseudos are compared on: `cleaned`, then lower-cased.
    public static func comparisonKey(_ pseudo: String) -> String {
        cleaned(pseudo).lowercased()
    }
}
