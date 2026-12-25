import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (the subject block of `metadataSection`, `:832-845`, `:914-931`; `.onChange(of:
// composerSubject)`, `:621-623`) @ 87fe0d1c (#1720, #545).
/// The subject field, in legacy's glass rectangle, under a line with its name and « N/70 »; what is typed past the limit is cut at once.
struct ComposerSubjectRow: View {
    let model: ReplyComposerModel
    let focused: FocusState<ComposerField?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Sujet").scaledFont(.caption)
                Spacer()
                Text(model.subjectCounter).scaledFont(.caption2)
            }
            .foregroundStyle(.secondary)
            TextField(model.subjectPlaceholder, text: Binding(get: { model.subject }, set: { model.update(subject: $0) }))
                .focused(focused, equals: .subject)
                .textInputAutocapitalization(.sentences)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .onSubmit { focused.wrappedValue = .text }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .rect(cornerRadius: 10))
        }
        .padding(.vertical, 10)
        // Not in the binding's setter: a setter that keeps the old value changes no state, so the field would keep showing what
        // was typed. Legacy cuts it the same way.
        .onChange(of: model.subject) { model.enforceSubjectLimit() }
    }
}
