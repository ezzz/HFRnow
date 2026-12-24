/// What a short notice shows: the toast, and a count that grows with every show so a repeated text is shown and announced
/// again and an old timer never hides a newer notice (#1541).
struct MenuFeedbackState: Equatable {
    private(set) var toast: ResultToastState?
    private(set) var serial = 0

    /// What it says, nil when nothing shows.
    var text: String? { toast?.text }

    /// Shows `toast`, replacing the one on screen.
    mutating func show(_ toast: ResultToastState) {
        self.toast = toast
        serial += 1
    }

    /// Hides the notice `serial` stands for; false (nothing changed) when a newer one replaced it.
    @discardableResult
    mutating func clear(serial: Int) -> Bool {
        guard serial == self.serial, toast != nil else { return false }
        toast = nil
        return true
    }
}
