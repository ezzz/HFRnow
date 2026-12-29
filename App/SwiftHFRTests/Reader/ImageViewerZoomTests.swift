@testable import SwiftHFR
import Testing
import UIKit

/// #1719: the viewer's double tap is legacy's (`MessagesView.swift:7289-7303, 7325-7335` @ 87fe0d1c).
@MainActor
struct ImageViewerZoomTests {
    /// A viewer of 400 x 800 points; the default picture has the same shape, so it fits exactly.
    private func viewer(picture size: CGSize = CGSize(width: 100, height: 200)) throws -> (view: ZoomScrollView, image: UIView) {
        let picture = UIGraphicsImageRenderer(size: size).image { $0.fill(CGRect(origin: .zero, size: size)) }
        let view = ZoomScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        view.show(try #require(picture.pngData()))
        view.layoutIfNeeded()
        return (view, try #require(view.viewForZooming(in: view)))
    }

    /// The point of the picture, as fitted, that is in the middle of the screen.
    private func middle(of view: ZoomScrollView, on image: UIView) -> CGPoint {
        image.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), from: view)
    }

    @Test func aDoubleTapZoomsTo2Point5AroundTheTapAndASecondOneGoesBack() throws {
        let (view, image) = try viewer()
        #expect(view.zoomScale == 1)
        view.toggleZoom(at: CGPoint(x: 150, y: 300), animated: false)
        #expect(abs(view.zoomScale - 2.5) < 0.001)
        // The tapped point of the picture is now in the middle of the screen.
        let centre = middle(of: view, on: image)
        #expect(abs(centre.x - 150) < 1 && abs(centre.y - 300) < 1, "\(centre)")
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

    @Test func aTapNearACornerStopsAtTheEdgeOfThePicture() throws {
        let (view, image) = try viewer()
        view.toggleZoom(at: CGPoint(x: 390, y: 790), animated: false)
        #expect(abs(view.zoomScale - 2.5) < 0.001)
        let centre = middle(of: view, on: image)
        #expect(abs(centre.x - 320) < 1 && abs(centre.y - 640) < 1, "\(centre)")
    }

    /// A wide picture, fitted to 400 x 200 between two insets of 300: at 2.5x it is 500 points high, still centred.
    @Test(arguments: [(tap: CGPoint(x: 150, y: 100), middle: 150.0), (tap: CGPoint(x: 10, y: 190), middle: 80.0)])
    func aWidePictureZoomsTo2Point5AndStaysCentredOnItsShortAxis(tap: CGPoint, middle expected: Double) throws {
        let (view, image) = try viewer(picture: CGSize(width: 200, height: 100))
        view.toggleZoom(at: tap, animated: false)
        #expect(abs(view.zoomScale - 2.5) < 0.001)
        let centre = middle(of: view, on: image)
        #expect(abs(centre.x - expected) < 1 && abs(centre.y - 100) < 1, "\(centre)")
    }
}
