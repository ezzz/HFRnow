import SwiftUI

// Out of TopicReaderView.swift, which reached SwiftLint's file length with LOT-134's entry.
/// The reader a link pushed, identified by its model.
struct LinkedReader: Hashable {
    let model: TopicReaderModel

    static func == (lhs: LinkedReader, rhs: LinkedReader) -> Bool { lhs.model === rhs.model }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(model)) }

    /// The binding of the navigation destination: set to nil by the system's back, it closes the linked reader.
    @MainActor static func binding(of model: TopicReaderModel) -> Binding<LinkedReader?> {
        Binding(
            get: { model.linkedReader.map(LinkedReader.init) },
            set: { if $0 == nil { model.closeLinkedReader() } }
        )
    }
}

/// Pushes the reader a link of `model` opened. `isAttached` false adds nothing: the stack around the reader does it
/// (`ReaderColumnStack`). A reader never changes it while it lives.
struct LinkedReaderDestination: ViewModifier {
    let model: TopicReaderModel
    let services: ReaderServices
    let composer: ComposerServices?
    var isAttached = true

    func body(content: Content) -> some View {
        if isAttached || DiagColumn.usesOld {
            content.navigationDestination(item: LinkedReader.binding(of: model)) { linked in
                // A private conversation too: it answers through its own page, as when opened from Messages (LOT-128, #1189).
                // Its identity: a column that stays (Bookmarks and Alertes Qualitay share one) can go from one pushed reader to another
                // without a pop, and the view's web controller and load belong to the model it was made with (#2017).
                if DiagColumn.usesOld {
                    TopicReaderView(model: linked.model, services: services, composer: composer)
                } else {
                TopicReaderView(model: linked.model, services: services, composer: composer)
                    .id(ObjectIdentifier(linked.model))
                }
            }
        } else {
            content
        }
    }
}

/// The stack of a detail column: the reader of the chosen row at its root, and above it the readers links push (LOT-137). `id` names
/// the reader shown: a new one is a new root view, whatever the row, with nothing left above it.
///
/// The stack stays when the reader changes, and the pushed readers are declared on it, not inside the root that is replaced (#2017).
/// With the identity on the stack itself, closing the pushed reader and replacing the view that had declared it came in the same
/// update: on iOS 26 the second sometimes won, and the split view's column kept the pushed reader above the new root.
struct ReaderColumnStack<ID: Hashable, Root: View>: View {
    let id: ID
    let model: TopicReaderModel
    let services: ReaderServices
    let composer: ComposerServices?
    /// The root `TopicReaderView`, with `linksPushOnColumn` set.
    @ViewBuilder let root: Root

    var body: some View {
        if DiagColumn.usesOld {
            let _ = DiagColumn.drew("old")
            ThemedNavigationStack { root }.id(id)
        } else {
            let _ = DiagColumn.drew("new")
            ThemedNavigationStack {
                root
                    .id(id)
                    .modifier(LinkedReaderDestination(model: model, services: services, composer: composer))
            }
        }
    }
}

/// Temporary: which code the column runs. `usesOld` is dev-swift's: the identity on the stack, the destination in the root.
@MainActor enum DiagColumn {
    static var usesOld = false
    static var drawn: Set<String> = []
    static func drew(_ name: String) { drawn.insert(name) }
}
