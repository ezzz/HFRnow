@testable import SwiftHFR
import Testing
import UIKit

/// #1719: the viewer's double tap is legacy's (`MessagesView.swift:7289-7303, 7325-7335` @ 87fe0d1c).
@MainActor
struct ImageViewerZoomTests {
    /// A viewer of 400 x 800 points showing a picture of the same shape, so it fits exactly.
    private func viewer() throws -> (view: ZoomScrollView, image: UIView) {
        let size = CGSize(width: 100, height: 200)
        let picture = UIGraphicsImageRenderer(size: size).image { $0.fill(CGRect(origin: .zero, size: size)) }
        let view = ZoomScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        view.show(try #require(picture.pngData()))
        view.layoutIfNeeded()
        return (view, try #require(view.viewForZooming(in: view)))
    }

    @Test func aDoubleTapZoomsTo2Point5AroundTheTapAndASecondOneGoesBack() throws {
        let (view, image) = try viewer()
        #expect(view.zoomScale == 1)
        view.toggleZoom(at: CGPoint(x: 150, y: 300), animated: false)
        #expect(abs(view.zoomScale - 2.5) < 0.001)
        // The tapped point of the picture is now in the middle of the screen.
        let middle = image.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), from: view)
        #expect(abs(middle.x - 150) < 1 && abs(middle.y - 300) < 1, "\(middle)")
        view.toggleZoom(at: CGPoint(x: 10, y: 10), animated: false)
        #expect(view.zoomScale == 1)
    }

    /// Any zoom, a pinched one included, goes back to the fitted picture; a hair above it does not count.
    @Test func theWayBackStartsJustAboveTheFittedScale() throws {
        let (view, _) = try viewer()
        view.zoomScale = 1.2
        view.toggleZoom(at: .zero, animated: false)
        #expect(view.zoomScale == 1)
        view.zoomScale = 1.005
        view.toggleZoom(at: CGPoint(x: 200, y: 400), animated: false)
        #expect(abs(view.zoomScale - 2.5) < 0.001)
    }

    @Test func aLowerMaximumCapsTheZoom() throws {
        let (view, _) = try viewer()
        view.maximumZoomScale = 2
        view.toggleZoom(at: CGPoint(x: 200, y: 400), animated: false)
        #expect(abs(view.zoomScale - 2) < 0.001)
    }
}
