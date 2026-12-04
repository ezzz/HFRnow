import CoreGraphics
import Observation
import SwiftUI

/// Where Noël soft's fir stands (#1652, operator decision O1 of 2026-12-04): its foot on the top edge of the bottom bars, its
/// trailing edge just left of the reader's reply button, or above the trailing tab of a list. In the window's coordinates.
nonisolated struct NoelFirAnchor: Equatable, Sendable {
    /// The top edge of the bottom bars (tab bar, toolbar, the reader's strip), or of the home indicator's inset without them.
    var barsTop: CGFloat
    /// Where the fir's trailing edge ends.
    var trailing: CGFloat

    /// What a screen is, for where the fir goes on it.
    enum Role: Equatable, Sendable {
        /// A list: the fir over its trailing tab (near the trailing edge without a tab bar).
        case list
        /// The reader with its controls in the system's bottom bar: left of the reply button.
        case readerBottomBar
        /// The reader with its controls in the strip above a visible tab bar (#649): left of the strip's reply button.
        case readerStrip
        /// The reader with its controls in the system's side column (the Duo's cover screen, its inner screen in landscape):
        /// no button at the bottom, the fir near the trailing edge of the reader's column.
        case readerRail
    }

    /// What a screen's geometry reader gives (measured, #1652): its safe-area frame in the window, whose bottom edge is the bars'
    /// top (tab bar, toolbar, the reader's strip) or the home indicator's inset without bars, and the insets beyond it.
    struct Screen: Equatable, Sendable {
        var frame: CGRect
        var insets: EdgeInsets
    }

    /// From the trailing edge of the screen's safe area to the fir's trailing edge, by role, measured on the iOS 27.2 simulator
    /// (#1652): the bottom bar's reply button, its trailing item, starts 76 pt in on a phone (the Duo's inner screen; the bar's
    /// margin is 33 pt) and 55 pt in on an iPad (margin 14 pt), so the fir ends 4 pt before it (on a 402 pt iPhone at the end of a
    /// page, iOS moves the « N / M » into « … » and the reply 136 pt in: the fir then stands above the refresh and reply pill,
    /// touching neither); the floating tab bar's trailing tab spans 25 to 120 pt in, so the fir (44 pt wide) stands over it; the
    /// strip (16 pt padding, a glass button about 50 pt wide) is not among the measured screens; the side column leaves the bottom
    /// free, near the edge.
    static func trailingInset(for role: Role, pad: Bool = false) -> CGFloat {
        switch role {
        case .list: listInset
        case .readerBottomBar: pad ? padBottomBarReplySlot : bottomBarReplySlot
        case .readerStrip: stripReplySlot
        case .readerRail: railInset
        }
    }

    static let listInset: CGFloat = 33
    static let bottomBarReplySlot: CGFloat = 80
    static let padBottomBarReplySlot: CGFloat = 59
    static let stripReplySlot: CGFloat = 70
    static let railInset: CGFloat = 16

    /// The system bottom bar's safe edge is 10 pt above its glass pills (measured: 788 against 798 on an iPhone 18 Pro, 1341
    /// against 1351 on the Duo's inner screen): the fir goes down 8 pt of it, its foot (`NoelFirLayout.barGap` above the anchor) 4 pt
    /// above the pills. The tab bar's platter starts at the safe edge (791), the strip's glass 4 pt below it (its padding).
    static func barsInset(for role: Role) -> CGFloat {
        switch role {
        case .readerBottomBar: 8
        case .readerStrip: 4
        case .list, .readerRail: 0
        }
    }

    /// `pad`: the device is an iPad, whose bars have narrower margins (`UIDevice.userInterfaceIdiom`, whatever the window).
    init(role: Role, screen: Screen, pad: Bool = false) {
        barsTop = screen.frame.maxY + Self.barsInset(for: role)
        trailing = screen.frame.maxX - Self.trailingInset(for: role, pad: pad)
    }

    init(barsTop: CGFloat, trailing: CGFloat) {
        self.barsTop = barsTop
        self.trailing = trailing
    }
}

/// The screens on show in one window and where each puts the fir; the fir follows the one on the right, the last shown among
/// equals (the reader's column beside a list; the screen pushed over another). Kept by `noelFirScreen(_:)`, one per window.
@MainActor
@Observable
final class NoelFirAnchors {
    /// What one screen reported: its role and geometry, and when it was shown.
    struct Report: Equatable, CustomStringConvertible {
        var role: NoelFirAnchor.Role
        var screen: NoelFirAnchor.Screen
        var order: Int
        var description: String { "\(role) frame \(screen.frame) insets \(screen.insets)" }
    }

    private var entries: [UUID: Report] = [:]
    @ObservationIgnored private var counter = 0
    /// The device is an iPad (`NoelFirAnchor.init(role:screen:pad:)`).
    let pad: Bool

    init(pad: Bool = false) {
        self.pad = pad
    }

    /// The screens on show, in the order they were shown.
    var reports: [Report] { entries.values.sorted { $0.order < $1.order } }

    /// The anchor the fir follows: the screen whose trailing edge is furthest right, the last shown among equals; nil when no
    /// screen on show reports one. A screen laid out off the window (a split's hidden sidebar, at negative x) is not on show.
    var current: NoelFirAnchor? {
        entries.values.filter { $0.screen.frame.maxX > 0 && $0.screen.frame.width > 0 }.max { lhs, rhs in
            (lhs.screen.frame.maxX.rounded(), lhs.order) < (rhs.screen.frame.maxX.rounded(), rhs.order)
        }.map { NoelFirAnchor(role: $0.role, screen: $0.screen, pad: pad) }
    }

    /// A screen appeared, or came back: it goes over the screens shown before it.
    func show(_ id: UUID, role: NoelFirAnchor.Role, screen: NoelFirAnchor.Screen) {
        counter += 1
        entries[id] = Report(role: role, screen: screen, order: counter)
    }

    /// The geometry or the role of a screen changed: it keeps its place in the order; one not on show yet is shown.
    func move(_ id: UUID, role: NoelFirAnchor.Role, screen: NoelFirAnchor.Screen) {
        guard let entry = entries[id] else { return show(id, role: role, screen: screen) }
        if entry.role != role || entry.screen != screen { entries[id] = Report(role: role, screen: screen, order: entry.order) }
    }

    /// A screen went (covered, popped, another tab).
    func hide(_ id: UUID) { entries[id] = nil }
}

extension ReaderBottomBar.Placement {
    /// Where the reader with its controls here puts the fir.
    var noelFirRole: NoelFirAnchor.Role {
        switch self {
        case .bottomBar: .readerBottomBar
        case .inset: .readerStrip
        case .rail: .readerRail
        }
    }
}

extension View {
    /// Reports this screen to the window's fir (#1652): lists through `listLook()`, the reader with its controls' placement.
    /// Nothing outside the app root (previews, test hosts), where the store is absent.
    func noelFirScreen(_ role: NoelFirAnchor.Role) -> some View { modifier(NoelFirScreenReport(role: role)) }
}

private struct NoelFirScreenReport: ViewModifier {
    let role: NoelFirAnchor.Role
    @Environment(NoelFirAnchors.self) private var anchors: NoelFirAnchors?
    @State private var id = UUID()
    @State private var screen: NoelFirAnchor.Screen?
    @State private var shown = false

    func body(content: Content) -> some View {
        if let anchors {
            content
                // Measured behind the screen, keyboard ignored: a field's keyboard moves neither the safe area read nor the fir
                // (#1625), and the screen's own frame and bars are what is read, whether its content runs under them or not.
                .background {
                    Color.clear
                        .onGeometryChange(for: NoelFirAnchor.Screen.self) { proxy in
                            NoelFirAnchor.Screen(frame: proxy.frame(in: .global), insets: proxy.safeAreaInsets)
                        } action: { screen in
                            self.screen = screen
                            if shown { anchors.move(id, role: role, screen: screen) }
                        }
                        .ignoresSafeArea(.keyboard)
                }
                .onChange(of: role) { _, role in
                    if shown, let screen { anchors.move(id, role: role, screen: screen) }
                }
                .onAppear {
                    shown = true
                    if let screen { anchors.show(id, role: role, screen: screen) }
                }
                .onDisappear {
                    shown = false
                    anchors.hide(id)
                }
        } else {
            content
        }
    }
}
