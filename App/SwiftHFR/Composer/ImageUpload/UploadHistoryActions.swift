/// The words of the upload history's swipe and its confirmation (#1869): « Retirer » alone left open whether the image went
/// from the list or from the host (operator, 2026-12-10). The delete from the host is `UploaderV2.deleteActionTitle`.
enum UploadHistoryActions {
    /// The swipe button: only the list entry goes.
    static let removeTitle = "Retirer de la liste"
    /// VoiceOver says the effect the button has on the image.
    static let removeAccessibilityLabel = "Retirer de la liste, l’image reste en ligne chez l’hébergeur"
    /// The confirmation's title and button.
    static let removalDialogTitle = "Retirer de la liste ?"
}
