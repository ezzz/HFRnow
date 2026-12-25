import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (smileyChipStyle, `:1786-1789`) @ 87fe0d1c (#545).
extension View {
    /// The glass capsule of the smiley panel's chips: a suggested search (`:2154-2171`) and a smiley's keywords (`:2553-2566`).
    func smileyChip() -> some View {
        glassEffect(.regular, in: .capsule).contentShape(.capsule)
    }
}
