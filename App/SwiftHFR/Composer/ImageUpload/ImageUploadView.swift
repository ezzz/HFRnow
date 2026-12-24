import HFRModels
import HFRStorage
import PhotosUI
import SwiftUI
import UIKit

// Port of HFRswift/Swift/AnswerView.swift (ReplyImageInsertionView :1801-1982, ReplyUploadedImageRow :1984-2046) @ 2440d79
// (GAP-090, GAP-091).
// LOT-103 (UX evolution b·operator, GAP-091): removal asks first and says the image stays online (legacy :1909 deleted silently).
// Differences: `PhotosPicker` instead of the `PHPickerViewController` wrapper; a tapped thumbnail opens the reader's own viewer
// (legacy `FullScreenPhotoViewer`, `AnswerView.swift:2933-2935`, `previewImage` :2945-2952, the row's button :2989-3002 @ 87fe0d1c);
// no "Preview" rendition (the engine has none); the first-use notice N1 before any upload. Legacy's wording and structure
// (`AnswerView.swift:2812-2915` @ 87fe0d1c, #1958): « Insérer image », sections « Upload », « Images uploadées », « URL manuelle »; its
// glass buttons and sheet background (`:2820-2856, 2909-2913, 2936, 3012-3021`, #545).
/// The panel "Insérer image": photos or camera, the size and BBCode choices, the uploaded images and a manual link. Thin: every
/// rule is in `ImageUploadModel`.
struct ImageUploadView: View {
    let model: ImageUploadModel
    /// Inserts the snippet in the composer and closes the panel.
    let onInsert: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?
    @State private var isShowingCamera = false
    @State private var manualURL = ""
    @State private var viewer: ImageViewerModel?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ThemedNavigationStack {
            List {
                uploadSection
                historySection
                manualSection
            }
            .navigationTitle("Insérer image")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SheetCloseToolbarItem { dismiss() }
            }
            .alert(AlertTitles.imageHostQuestion, isPresented: askingNotice) {
                Button("Annuler", role: .cancel) { model.declineNotice() }
                Button("Continuer") { model.acceptNotice() }
            } message: {
                Text(model.noticeMessage)
            }
            .confirmationDialog(
                UploadHistoryActions.removalDialogTitle, isPresented: askingRemoval, titleVisibility: .visible,
                presenting: model.pendingRemoval
            ) { image in
                Button(UploadHistoryActions.removeTitle, role: .destructive) { Task { await model.confirmRemoval(image) } }
                Button("Annuler", role: .cancel) {}
            } message: { _ in
                Text(ImageUploadModel.removalMessage)
            }
            // The full-size image of a tapped thumbnail, in the reader's own viewer (legacy `AnswerView.swift:2933-2935` @ 87fe0d1c).
            .fullScreenCover(item: $viewer) { ImageViewerView(model: $0) }
            .fullScreenCover(isPresented: $isShowingCamera) {
                CameraPicker(
                    onCancel: { isShowingCamera = false },
                    onPick: { data in
                        isShowingCamera = false
                        Task { await submit(data) }
                    }
                )
                .ignoresSafeArea()
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                photo = nil
                Task { await submit(try? await item.loadTransferable(type: Data.self)) }
            }
        }
        .task { await model.load() }
        .presentationDetents([.large])
        .glassSheetBackground()
    }

    private func submit(_ data: Data?) async {
        guard let data else { return model.pickFailed() }
        await model.submit(data)
    }

    private var askingNotice: Binding<Bool> {
        // The alert's buttons decide: SwiftUI also sets this to false on "Continuer", before the accept runs.
        Binding(get: { model.isAskingNotice }, set: { _ in })
    }

    private var askingRemoval: Binding<Bool> {
        // A tap outside the dialog cancels; the confirm button gets the image from `presenting`, not from the cleared state.
        Binding(get: { model.pendingRemoval != nil }, set: { if !$0 { model.cancelRemoval() } })
    }

    private var canUseCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    private var uploadSection: some View {
        ThemedSection("Upload") {
            if model.canUpload {
                HStack(spacing: 12) {
                    PhotosPicker(selection: $photo, matching: .images) { sourceLabel("Photos", symbol: "photo.on.rectangle") }
                    Button { isShowingCamera = true } label: { sourceLabel("Caméra", symbol: "camera") }
                        .disabled(!canUseCamera)
                }
                .modifier(SourceButtonStyle(isProminent: colorScheme == .light))
                .controlSize(.large)
                .disabled(model.isUploading)
                // Legacy's caption over a segmented picker (`AnswerView.swift:2857-2865` @ 87fe0d1c).
                VStack(alignment: .leading) {
                    Text("Dimension maximale").font(.caption).foregroundStyle(.secondary)
                    Picker("Dimension maximale", selection: Binding(get: { model.maxDimension }, set: { model.maxDimension = $0 })) {
                        ForEach(RehostMaxDimension.allCases.reversed(), id: \.self) { Text("\($0.rawValue) px").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            } else {
                Text("L'envoi d'images n'est pas disponible dans cette version. Vous pouvez insérer un lien.")
                    .foregroundStyle(.secondary)
            }
            if model.isUploading { ProgressView("Upload en cours...") }
            if let message = model.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            if let warning = model.historyWarning {
                Text(warning).font(.footnote).foregroundStyle(.secondary)
            }
            if model.historyIsUnreadable {
                UnreadableDataRecoveryButton(content: "les images uploadées") { await model.discardUnreadableHistory() }
                    .font(.footnote)
            }
        }
    }

    /// « Photos » and « Caméra »: white on the prominent glass of the light theme (`AnswerView.swift:2810, 2820-2856` @ 87fe0d1c).
    private func sourceLabel(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .frame(maxWidth: .infinity)
            .foregroundStyle(colorScheme == .light ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
    }

    private var historySection: some View {
        ThemedSection("Images uploadées") {
            Picker("Type de bbcode", selection: Binding(get: { model.linkMode }, set: { model.linkMode = $0 })) {
                Text("Image et lien").tag(RehostLinkMode.imageWithLink)
                Text("Image sans lien").tag(RehostLinkMode.imageNoLink)
                Text("Lien seul").tag(RehostLinkMode.linkOnly)
            }
            .pickerStyle(.segmented)
            if model.history.isEmpty {
                Text("Aucune image uploadée.").foregroundStyle(.secondary)
            }
            ForEach(model.history) { image in
                UploadedImageRow(
                    image: image, thumbnails: model.thumbnails,
                    onOpen: { viewer = UploadedImageViewer.model(for: image, host: model.services.thumbnailHost) },
                    onInsert: { variant in onInsert(model.snippet(for: image, variant: variant)) }
                )
                    .swipeActions(allowsFullSwipe: false) {
                        Button(UploadHistoryActions.removeTitle, systemImage: "trash") { model.requestRemoval(image) }
                            .accessibilityLabel(UploadHistoryActions.removeAccessibilityLabel)
                            .tint(.red)
                    }
            }
            if let notice = model.removalNotice {
                Text(notice).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var manualSection: some View {
        ThemedSection("URL manuelle") {
            TextField("https://...", text: $manualURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            Button("Insérer") {
                if let snippet = model.manualSnippet(for: manualURL) { onInsert(snippet) }
            }
            .buttonStyle(.glass)
            .foregroundStyle(.primary)
            .disabled(ImageUploadModel.manualURL(manualURL) == nil)
        }
    }
}

/// Prominent glass in light, glass in dark (`prefersProminentPrimaryButtons`, `AnswerView.swift:2810` @ 87fe0d1c).
private struct SourceButtonStyle: ViewModifier {
    let isProminent: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if isProminent { content.buttonStyle(.glassProminent) } else { content.buttonStyle(.glass) }
    }
}

extension View {
    /// Presents the image panel as a sheet; `onInsert` gets the snippet and the sheet closes.
    func imageUploadSheet(
        isPresented: Binding<Bool>, model: ImageUploadModel, onDismiss: @escaping () -> Void, onInsert: @escaping (String) -> Void
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            ImageUploadView(model: model) { snippet in
                onInsert(snippet)
                isPresented.wrappedValue = false
            }
        }
    }
}

/// One uploaded image: its thumbnail (a button that shows the image full size, legacy `ReplyUploadedImageRow`,
/// `AnswerView.swift:2989-3002` @ 87fe0d1c), size and one button per rendition the host returned.
private struct UploadedImageRow: View {
    let image: RehostedImage
    let thumbnails: SmileyImageLoader
    /// Shows the image full size (`UploadedImageViewer`).
    let onOpen: () -> Void
    let onInsert: (RehostImageVariant) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button(action: onOpen) {
                    RemoteThumbnail(url: image.url(for: .mini), loader: thumbnails)
                        .frame(width: 56, height: 56)
                        .clipShape(.rect(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Afficher l'image")
                VStack(alignment: .leading, spacing: 2) {
                    if let width = image.width, let height = image.height { Text("\(max(width, height)) px").font(.footnote) }
                    Text(image.fullURL.absoluteString).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            HStack(spacing: 8) {
                ForEach(image.availableVariants, id: \.self) { variant in
                    Button { onInsert(variant) } label: { Text(Self.title(variant)).frame(maxWidth: .infinity) }
                }
            }
            .buttonStyle(.glass)
            .foregroundStyle(.primary)
            .controlSize(.small)
        }
    }

    private static func title(_ variant: RehostImageVariant) -> String {
        switch variant {
        case .full: "Maxi"
        case .medium: "Medium"
        case .mini: "Mini"
        }
    }
}

// Port of HFRswift/Swift/AnswerView.swift (ReplyUIKitImagePicker :2048-2096) @ 2440d79.
/// The system camera; the photo comes back as JPEG bytes (the preparer applies the orientation and drops the metadata).
private struct CameraPicker: UIViewControllerRepresentable {
    let onCancel: () -> Void
    let onPick: (Data?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCancel: onCancel, onPick: onPick) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let onCancel: () -> Void
        private let onPick: (Data?) -> Void

        init(onCancel: @escaping () -> Void, onPick: @escaping (Data?) -> Void) {
            self.onCancel = onCancel
            self.onPick = onPick
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onCancel() }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            onPick((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 1))
        }
    }
}
