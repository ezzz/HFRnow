import Foundation
import Testing

/// #1832 (operator, 2026-12-09): under the Legacy theme only, the reader takes legacy's sheet with legacy's preferences. The sheet
/// legacy loads is `style-liste-light.css` alone (`Classes/ObjCTopicHTMLRenderer.m:28` @ 87fe0d1c; the dark file is dead,
/// `OnlineMessagesTableViewController.m:1626-1630`), and classic / modern is 8 variables (`applyMessageStyleIfNeeded`,
/// `MessagesView.swift:1822-1838`), whose dark values are `MessageWebLegacyThemeVariables` (`:2830-2866`). These source tests hold the
/// sheet's contract on Linux; `ReaderLegacySheetWebTests` measures the same values in the real reader.
struct ReaderLegacySheetSourceTests {
    private static let reader = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR/Reader")

    private static func text(_ path: String) throws -> String {
        try String(contentsOf: reader.appending(path: path), encoding: .utf8)
    }

    /// The sheet without its comments, so a rule named in a comment is not a rule.
    private static func legacySheet() throws -> String {
        let source = try text("Resources/reader-legacy.css")
        return source.replacing(/\/\*[\s\S]*?\*\//, with: "")
    }

    /// Selectors of every style rule (those inside an `@media` included), in order.
    static func selectors(of css: String) -> [String] {
        var result: [String] = []
        var current = ""
        for character in css {
            switch character {
            case "{":
                let selector = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !selector.hasPrefix("@") { result.append(selector) }
                current = ""
            case "}", ";":
                current = ""
            default:
                current.append(character)
            }
        }
        return result
    }

    /// The declarations of every rule whose selector is exactly `selector`, joined (a selector can have several rules).
    private static func body(of selector: String, in css: String) -> String? {
        var bodies: [String] = []
        var rest = css[...]
        while let start = rest.range(of: selector + " {") ?? rest.range(of: selector + "{"),
              let end = rest[start.upperBound...].firstIndex(of: "}") {
            bodies.append(String(rest[start.upperBound..<end]))
            rest = rest[end...]
        }
        return bodies.isEmpty ? nil : bodies.joined(separator: "\n")
    }

    @Test func everyRuleOfTheSheetIsScopedToTheLegacyTheme() throws {
        let sheet = try Self.legacySheet()
        let selectors = Self.selectors(of: sheet)
        #expect(!selectors.isEmpty)
        // The scope is kept for its specificity alone (nothing sets `data-app-theme` since #1900; #1902 folds the sheets).
        for selector in selectors {
            for part in selector.split(separator: ",") {
                let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
                #expect(trimmed.hasPrefix(":root:not([data-app-theme])"), "not scoped: \(part)")
            }
        }
    }

    @Test func theSheetSetsLegacysVariablesPerStyle() throws {
        let sheet = try Self.legacySheet()
        let modern = try #require(Self.body(of: ":root:not([data-app-theme]) body.style-modern", in: sheet))
        let classic = try #require(Self.body(of: ":root:not([data-app-theme]) body.style-classic", in: sheet))
        // `applyMessageStyleIfNeeded`, `MessagesView.swift:1822-1838` @ 87fe0d1c.
        for name in ["--message-content-padding-top", "--message-header-left-margin-top", "--color-message-header-background",
                     "--color-message-header-me-background", "--color-message-header-love-background",
                     "--message-content-right-width"] {
            #expect(modern.contains(name + ":"), "modern lacks \(name)")
            #expect(classic.contains(name + ":"), "classic lacks \(name)")
        }
        #expect(modern.contains("--message-content-right-width: calc(100% - 52px)"))
        #expect(classic.contains("--message-content-right-width: calc(100% - 10px)"))
        #expect(modern.contains("--message-content-padding-top: 0px"))
        #expect(classic.contains("--message-content-padding-top: calc(8 * var(--px))"))
        #expect(modern.contains("--message-header-left-margin-top: calc(6 * var(--px))")
                && classic.contains("--message-header-left-margin-top: calc(8 * var(--px))"))
        // The ordinary modern header is on the message's own background (no tint, #1829), the classic one neutral grey, not the accent.
        #expect(modern.contains("--color-message-header-background: transparent"))
        #expect(classic.contains("--color-message-header-background: rgb(244, 244, 244)"))
        // Own header: 3 % accent in modern, 15 % in classic (`MessageWebLegacyThemeVariables`, `MessagesView.swift:2845`).
        #expect(modern.contains("--color-message-header-me-background: color-mix(in srgb, var(--action) 3%, transparent)"))
        #expect(classic.contains("--color-message-header-me-background: color-mix(in srgb, var(--action) 15%, transparent)"))
        // Love header: 40 % in modern, 100 % in classic (`:2847`).
        #expect(modern.contains("--color-message-header-love-background: color-mix(in srgb, var(--love) 40%, transparent)"))
        #expect(classic.contains("--color-message-header-love-background: var(--love)"))
    }

    @Test func theClassicHeaderIsGreyInDarkToo() throws {
        let sheet = try Self.legacySheet()
        #expect(sheet.contains("@media (prefers-color-scheme: dark)"))
        let darkSheet = sheet.components(separatedBy: "@media (prefers-color-scheme: dark)")[1]
        let dark = try #require(Self.body(of: ":root:not([data-app-theme]) body.style-classic", in: darkSheet))
        #expect(dark.contains("--color-message-header-background: rgb(30, 31, 34)"))
        // `textColor2`, the rule's colour: rgb(224, 224, 224) in light, rgb(60, 60, 60) in dark (`ThemeColors.m:251-257`).
        let darkText = try #require(Self.body(of: ":root:not([data-app-theme]) body", in: darkSheet))
        #expect(darkText.contains("--color-text2: rgb(60, 60, 60)"))
        let lightText = try #require(Self.body(of: ":root:not([data-app-theme]) body", in: sheet))
        #expect(lightText.contains("--color-text2: rgb(224, 224, 224)"))
    }

    @Test func theHeadersReadTheVariablesAndTheClassicHeaderIsNotTheAccent() throws {
        let sheet = try Self.legacySheet()
        let header = try #require(Self.body(of: ":root:not([data-app-theme]) .message .header", in: sheet))
        #expect(header.contains("background: var(--color-message-header-background)"))
        let own = try #require(Self.body(of: ":root:not([data-app-theme]) .message.me .header", in: sheet))
        #expect(own.contains("background: var(--color-message-header-me-background)"))
        let love = try #require(Self.body(of: ":root:not([data-app-theme]) .message.whitelist .header", in: sheet))
        #expect(love.contains("background: var(--color-message-header-love-background)"))
        // `.ios7 .message.mode .header`, `style-liste-light.css:599-604`.
        let modo = try #require(Self.body(of: ":root:not([data-app-theme]) .message.mode .header", in: sheet))
        #expect(modo.contains("background: var(--modo)"))
        // The paddings and the pseudo's top margin are the variables' (`:221`, `:310`).
        let content = try #require(Self.body(of: ":root:not([data-app-theme]) .message .content", in: sheet))
        #expect(content.contains("padding-top: var(--message-content-padding-top)"))
        // The content spans the message like the header (`style-liste-light.css:308-326`): same negative margin, text kept in place.
        #expect(content.contains("margin: 0 calc(-1 * var(--edge))"))
        #expect(content.contains("padding-left: calc(var(--edge) + var(--text-inset))"))
        // The 2 px bar of an own or love post is inside `--text-inset`: taken off, or the text moves 2 px right.
        let scope = ":root:not([data-app-theme])"
        let barred = try #require(Self.body(of: "\(scope) .message.me .content,\n\(scope) .message.whitelist .content", in: sheet))
        #expect(barred.contains("padding-left: calc(var(--edge) + var(--text-inset) - 2px)"))
        let byline = try #require(Self.body(of: ":root:not([data-app-theme]) .message .byline", in: sheet))
        #expect(byline.contains("padding-top: var(--message-header-left-margin-top)"))
    }

    @Test func theBuilderLinksTheLegacySheetAfterTheBaseOne() throws {
        let builder = try Self.text("TopicHTMLBuilder.swift")
        let base = try #require(builder.range(of: "resource/reader.css\">"))
        let legacy = try #require(builder.range(of: "resource/reader-legacy.css\">"))
        #expect(base.upperBound <= legacy.lowerBound)
        let controller = try Self.text("ReaderWebController.swift")
        #expect(controller.contains("\"reader-legacy\""))
        // The dead dark sheet is not ported (#1832 citation fix).
        #expect(!controller.contains("style-liste-dark") && !builder.contains("href=\"\\(scheme)://resource/style-liste"))
    }

    /// Operator, 2026-12-09: no « Nouveau » chip and no toned-down own-post bar under Legacy.
    @Test func theNewLineIsLegacysAndTheOwnBarIsTheAccent() throws {
        let sheet = try Self.legacySheet()
        let line = try #require(Self.body(of: ":root:not([data-app-theme]) .separator1", in: sheet))
        #expect(line.contains("border-top: 2px solid") && line.contains("margin: 0"))
        let chip = try #require(Self.body(of: ":root:not([data-app-theme]) .separator1::after", in: sheet))
        #expect(chip.contains("content: none"))
        // The rule is legacy's: the header's own 1 px top border in `--color-text2` (a light grey), none below the message.
        let header = try #require(Self.body(of: ":root:not([data-app-theme]) .message .header", in: sheet))
        #expect(header.contains("border-top: 1px solid var(--color-text2)"))
        #expect(header.contains("padding: calc(5 * var(--px)) var(--edge) 0"))
        let article = try #require(Self.body(of: ":root:not([data-app-theme]) .message", in: sheet))
        #expect(article.contains("border-bottom-width: 0") && article.contains("padding-top: 0"))
        #expect(sheet.contains("border-left-color: var(--action)"))
    }
}
