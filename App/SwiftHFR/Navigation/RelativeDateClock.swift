import SwiftUI

/// Keeps the time a list's relative dates (« il y a 3 min ») are told against current (#1510): the rows carry it in their
/// value, so it must move whenever the label could change. It is read again when the list appears (back from a reader, its
/// tab shown again), when the window comes back, and every minute while the list is shown; a load sets its own time
/// (`ContentLoader.loadedAt`), and the list uses the later of the two.
struct RelativeDateClock: ViewModifier {
    @Binding var now: Date
    /// The clock to read; a test sets the list loader's.
    let clock: @MainActor () -> Date
    @Environment(\.sceneIsAway) private var isAway

    func body(content: Content) -> some View {
        content
            .onAppear { now = clock() }
            .onChange(of: isAway) { _, away in if !away { now = clock() } }
            .task {
                // The labels count minutes: once a minute is enough, and the task ends with the list.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    if !Task.isCancelled { now = clock() }
                }
            }
    }
}

extension View {
    /// Keeps `now` current for the list's relative dates (`RelativeDateClock`).
    func relativeDateClock(_ now: Binding<Date>, clock: @escaping @MainActor () -> Date) -> some View {
        modifier(RelativeDateClock(now: now, clock: clock))
    }
}
