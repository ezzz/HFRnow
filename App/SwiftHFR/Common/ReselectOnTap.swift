import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (selectTopic) @ 87fe0d1c, `:2213-2217`: legacy acts on every tap of a row, the selected one
// included. Differences: `List(selection:)` is not guaranteed to write an unchanged selection, so the tap writes it itself (#1852).
extension View {
    /// Writes `item` to `selection` when the row is tapped, the row already selected included, so a model's `didSet` sees a re-tap.
    /// A simultaneous gesture: the list's own selection and the row's buttons and menus keep working. `onTap` runs after the write.
    func reselectOnTap<Item: Hashable>(
        _ item: Item, in selection: Binding<Item?>, onTap: @escaping @MainActor () -> Void = {}
    ) -> some View {
        simultaneousGesture(TapGesture().onEnded {
            ReselectOnTap.apply(item, to: selection)
            onTap()
        })
    }
}

/// What a tap on a selected row writes.
enum ReselectOnTap {
    /// Writes `item` to `selection` again, whatever it holds.
    static func apply<Item>(_ item: Item, to selection: Binding<Item?>) {
        selection.wrappedValue = item
    }
}
