import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (body: `ReplyTextEditor` in `composerEditorStyle`, `:470-482`, `:1748-1760`) @ 87fe0d1c.
// Differences: SwiftUI's `TextEditor` (LOT-084); inserted images as chips at its top (GAP-653).
/// The composer's editor (#653): the image chips, then the text in a rounded glass card that fills the composer's height.
struct ComposerEditorCard: View {
    let model: ReplyComposerModel
    let formatting: ComposerFormattingModel
    @Binding var selection: TextSelection?
    let focused: FocusState<ComposerField?>.Binding
    /// The chips of the images still in the text.
    let chips: [ComposerImageChip]
    /// The image panel's thumbnail loader, shared with its history (#1193).
    let thumbnails: SmileyImageLoader
    let removeChip: (ComposerImageChip) -> Void
    private static let cornerRadius: CGFloat = 18

    var body: some View {
        VStack(spacing: 0) {
            if !chips.isEmpty {
                ComposerImageChipsRow(
                    chips: chips, thumbnails: thumbnails, isEnabled: model.canEdit, remove: removeChip
                )
                    .frame(height: ComposerImageChipsRow.height)
            }
            editor
                .frame(maxHeight: .infinity)
                .padding(.horizontal, 8)
                .composerProbe(.editor)
        }
        .clipShape(.rect(cornerRadius: Self.cornerRadius))
        .composerProbe(.card)
        .glassEffect(.regular, in: .rect(cornerRadius: Self.cornerRadius))
    }

    private var editor: some View {
        TextEditor(text: Binding(get: { model.text }, set: { model.update(text: $0) }), selection: $selection)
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
            .onChange(of: formatting.cursorRevision) {
                // The edit already changed the text: place the caret where the engine says, never at the end.
                let text = model.text
                let offset = min(formatting.selectedRange.location, text.utf16.count)
                // Focus is not taken here: `start()` places the caret too, and a new message opens on its recipient field.
                selection = TextSelection(insertionPoint: String.Index(utf16Offset: offset, in: text))
            }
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
