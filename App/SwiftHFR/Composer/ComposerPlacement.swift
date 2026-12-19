import SwiftUI
import UIKit

// Port of HFRswift/Swift/MessagesView.swift (the reader's composer, `coverVerticalFullScreen`, :5429-5443) @ 87fe0d1c. Differences:
// a sheet on an iPad (#855); the lists' composers (a new topic, a new MP) keep their sheet, as legacy's new topic
// (`MainWindow.swift:905-921` @ 87fe0d1c).
/// Where the reader shows its composers (a reply, the edit of one's message, the author menu's MP): legacy's full-screen cover on
/// an iPhone, at any width, and a sheet on an iPad.
enum ComposerPlacement: Equatable {
    /// A sheet over the reader.
    case sheet
    /// Legacy's full-screen cover over the reader (#855).
    case cover

    /// The reader's composers: legacy's cover on an iPhone, a sheet on an iPad.
    static func reader(isPhone: Bool) -> ComposerPlacement {
        isPhone ? .cover : .sheet
    }

    /// Whether the scene is an iPhone: the idiom `RootLayout` decides and publishes (`\.rootLayoutIdiom`, so every placement of the
    /// scene reads the one idiom, #1549), the device's outside the roots (a reader hosted alone, a preview).
    @MainActor static func isPhone(rootIdiom: UIUserInterfaceIdiom?) -> Bool {
        (rootIdiom ?? UIDevice.current.userInterfaceIdiom) == .phone
    }

    /// The reader's placement in this scene, with the root's idiom (`rootIdiom`, the environment's `\.rootLayoutIdiom`).
    @MainActor static func reader(rootIdiom: UIUserInterfaceIdiom?) -> ComposerPlacement {
        reader(isPhone: isPhone(rootIdiom: rootIdiom))
    }
}

/// The settings a composer sheet gives its presentation (a list's composer, an iPad's reader composer): legacy's full height
/// (`.large`) and no swipe-down while a send runs or after one that may have posted. None for legacy's full-screen cover.
struct ComposerSheetSettings: ViewModifier {
    let isSheet: Bool
    /// Blocked while a send runs and after an unconfirmed one (« Fermer » or « Voir le sujet » then close as `.checkTopic`, so
    /// the reader shows where the reply may be); otherwise a swipe down closes and the text is kept as the draft (#1943).
    let dismissDisabled: Bool

    func body(content: Content) -> some View {
        if isSheet {
            content
                .presentationDetents([.large])
                .interactiveDismissDisabled(dismissDisabled)
        } else {
            content
        }
    }
}
