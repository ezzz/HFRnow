import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (body: `ReplyTextEditor` in `composerEditorStyle`, `:470-482`, `:1748-1760`) @ 87fe0d1c.
// Difference: SwiftUI's `TextEditor` (LOT-084), which refuses keyboard emoji after the fact (#437). An inserted image is
// its BBCode snippet in the text only, as legacy (#1942).
/// The composer's editor (#653): the text in a rounded glass card that fills the composer's height.
struct ComposerEditorCard: View {
    let model: ReplyComposerModel
    let formatting: ComposerFormattingModel
    @Binding var selection: TextSelection?
    let focused: FocusState<ComposerField?>.Binding
    private static let cornerRadius: CGFloat = 18

    var body: some View {
        editor
            .frame(maxHeight: .infinity)
            .padding(.horizontal, 8)
            .composerProbe(.editor)
            .clipShape(.rect(cornerRadius: Self.cornerRadius))
            .composerProbe(.card)
            .glassEffect(.regular, in: .rect(cornerRadius: Self.cornerRadius))
    }

    private var editor: some View {
        TextEditor(text: Binding(get: { model.editorText }, set: { formatting.type($0) }), selection: $selection)
            .focused(focused, equals: .text)
            .scaledFont(.body)
            .scrollContentBackground(.hidden)
            .disabled(!model.canEdit)
            .overlay {
                if model.isRestoring { ProgressView() }
            }
            .accessibilityLabel(model.isNewMessage || model.isNewTopic || model.isEdit ? "Texte du message" : "Texte de la réponse")
            .onChange(of: selection) { _, newValue in
                formatting.selectedRange = Self.syncedRange(newValue, current: formatting.selectedRange, in: model.text)
            }
            // A keyboard emoji was refused (#437): the editor shows it until its text changes, so it is given the real one back.
            .onChange(of: model.refusedText) { formatting.dropRefusedInsertion() }
            .onChange(of: formatting.cursorRevision) {
                // The edit already changed the text: place the caret where the engine says, never at the end.
                let text = model.text
                // Focus is not taken here: `start()` places the caret too, and a new message opens on its recipient field.
                selection = Self.selection(formatting.selectedRange, in: text)
            }
    }

    /// `range` (UTF-16) as the editor's selection; what is past the end of `text` is left out.
    static func selection(_ range: NSRange, in text: String) -> TextSelection {
        let start = String.Index(utf16Offset: min(range.location, text.utf16.count), in: text)
        guard range.length > 0 else { return TextSelection(insertionPoint: start) }
        return TextSelection(range: start..<String.Index(utf16Offset: min(range.upperBound, text.utf16.count), in: text))
    }

    private static func end(of text: String) -> NSRange { NSRange(location: text.utf16.count, length: 0) }

    /// The range the model keeps after the editor reported `selection`: a nil selection (focus lost) keeps `current` (#910).
    static func syncedRange(_ selection: TextSelection?, current: NSRange, in text: String) -> NSRange {
        guard let selection else { return current }
        return range(of: selection, in: text)
    }

    /// The first selected range as a UTF-16 `NSRange`.
    private static func range(of selection: TextSelection, in text: String) -> NSRange {
        switch selection.indices {
        case .selection(let range) where range.upperBound <= text.endIndex: NSRange(range, in: text)
        case .multiSelection(let set):
            // A stale index (the text changed meanwhile) falls back to the end instead of trapping.
            if let first = set.ranges.first, first.upperBound <= text.endIndex { NSRange(first, in: text) } else { end(of: text) }
        default: end(of: text)
        }
    }
}
