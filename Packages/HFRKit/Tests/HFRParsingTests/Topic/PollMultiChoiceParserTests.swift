// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import HFRModels
import Testing
@testable import HFRParsing

/// #2018: the vote form of a multi-choice poll (`R111a`, captured logged out), as legacy read it (`PollData.swift:200-250` @ 87fe0d1c).
@Suite("Poll parser: multi-choice")
struct PollMultiChoiceParserTests {
    private static let capture = "R111a-poll-multi-choice-vote-form-anon"
    private static let hint = "Sondage à 7 choix possibles."

    @Test("R111a: seven choices, seven checkbox answers with their own field names, the hidden fields of a single-choice form")
    func multiChoiceForm() throws {
        let page = try PollParser.poll(in: Fixture.capture(Self.capture))
        let poll = try #require(page)
        #expect(poll.question == "Le McBaguette 2020, votre avis ?")
        #expect(poll.maxChoices == 7)
        #expect(poll.footer == nil)
        #expect(poll.notice == nil)
        guard case .votable(let options, let hidden) = poll.kind else {
            Issue.record("Expected a voting form")
            return
        }
        #expect(options.map(\.id) == Array(1...7))
        #expect(options.map(\.fieldName) == (1...7).map { "reponse\($0)" })
        #expect(options.map(\.text) == [
            "Bon, j'en reprendrais.", "Pas ouf mais pas mauvais non plus.", "Dégueulasse, ne mérite clairement pas la hype.",
            "Était meilleurs dans mon souvenir (2012).", "Obi-Wan Kenoby ne mange que des McSabreLaser.", "???", "PROFIT !"
        ])
        #expect(hidden == [
            "cat": "13", "p": "1", "page": "1", "sondage": "1", "owntopic": "0",
            "subcat": "433", "numeropost": "51522", "hash_check": ""
        ])
    }

    @Test("The page parser gives the multi-choice poll too")
    func pageParser() throws {
        let page = try TopicPageParser.parse(
            html: Fixture.capture(Self.capture),
            pageURL: "https://forum.hardware.fr/hfr/Discussions/Viepratique/sujet_51522_1.htm"
        )
        #expect(page.poll?.maxChoices == 7)
    }

    @Test("maxChoices is the hint's number, not the number of answers", arguments: [2, 3, 10])
    func hintGivesTheLimit(choices: Int) throws {
        let html = try Fixture.capture(Self.capture)
        #expect(html.contains(Self.hint))
        let poll = try PollParser.poll(in: html.replacing(Self.hint, with: "Sondage à \(choices) choix possibles."))
        #expect(poll?.maxChoices == choices)
    }

    @Test("A number in the question or in an answer is not the hint")
    func onlyTheHintCounts() throws {
        let html = """
            <div class="sondage"><b class="s2">Parmi 3 choix possibles ?</b><br /><br /><ol type="1">
            <li><input type="radio" value="1" id="sond1" name="reponse" /><label for="sond1">2 choix possibles</label></li></ol></div>
            """
        #expect(try PollParser.poll(in: html)?.maxChoices == 1)
    }

    @Test("Checkboxes without the hint, radios under it, and a checkbox value other than 1 are refused, not guessed")
    func otherShapes() throws {
        let html = try Fixture.capture(Self.capture)
        let type = ParsingError.invalidValue(field: "poll answer input type")
        for hint in ["", "Sondage à 1 choix possible."] {
            #expect(throws: type) { try PollParser.poll(in: html.replacing(Self.hint, with: hint)) }
        }
        let radio = html.replacing("type=\"checkbox\" value=\"1\" id=\"sond2\"", with: "type=\"radio\" value=\"1\" id=\"sond2\"")
        #expect(radio != html)
        #expect(throws: type) { try PollParser.poll(in: radio) }
        let value = html.replacing("value=\"1\" id=\"sond2\"", with: "value=\"2\" id=\"sond2\"")
        #expect(value != html)
        #expect(throws: ParsingError.invalidValue(field: "poll answer value")) { try PollParser.poll(in: value) }
    }
}
