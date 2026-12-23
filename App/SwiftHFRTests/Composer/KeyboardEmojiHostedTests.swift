import SwiftUI
@testable import SwiftHFR
import Testing
import UIKit

/// The real editor (#437): a refused insertion leaves the screen too, not only the model. SwiftUI could keep what was typed.
@MainActor
@Suite(.serialized)
struct KeyboardEmojiHostedTests {
    @Test func theEditorDropsAnEmojiAndKeepsItsTextAndCaret() async throws {
        let model = ComposerFixture.model(poster: ScriptedPoster([]))
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.effectiveGeometry.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: ReplyComposerView(model: model) { _ in })
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        await until { model.canEdit && Self.editor(in: window)?.isEditable == true }
        let editor = try #require(Self.editor(in: window))

        editor.insertText("Bonjour toi")
        await until { model.text == "Bonjour toi" }
        try #require(model.text == "Bonjour toi")
        editor.selectedRange = NSRange(location: 7, length: 0)
        editor.insertText("✅")
        await until { model.refusedText == nil && editor.text == "Bonjour toi" }
        #expect(editor.text == "Bonjour toi")
        #expect(model.text == "Bonjour toi")

        await until { editor.selectedRange.location == 7 }
        #expect(editor.selectedRange == NSRange(location: 7, length: 0))
    }

    private static func editor(in view: UIView) -> UITextView? {
        if let found = view as? UITextView { return found }
        for child in view.subviews { if let found = editor(in: child) { return found } }
        return nil
    }
}
