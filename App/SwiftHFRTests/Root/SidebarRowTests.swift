@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #2056: the rows of the split's sidebar are legacy's (`iPadSidebarRow`, `MainWindow.swift:2365-2382` @ 87fe0d1c).
@MainActor
struct SidebarRowTests {
    /// How many red pixels the row draws, on white.
    private func redPixels(_ destination: SidebarDestination, unread: Int) throws -> Int {
        let row = SidebarRow(destination: destination, unread: unread).frame(width: 220, height: 44).background(.white)
            .environment(\.colorScheme, .light)
        let image = try #require(ImageRenderer(content: row).cgImage)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        #expect(drawn)
        return stride(from: 0, to: data.count, by: 4).count { data[$0] > 200 && data[$0 + 1] < 110 && data[$0 + 2] < 110 }
    }

    @Test func theCountIsARedCapsuleAndNothingAtZero() throws {
        #expect(try redPixels(.tab(.messages), unread: 0) == 0)
        #expect(try redPixels(.tab(.messages), unread: 3) > 60)
    }

    @Test func onlyTheAccountsDeletionIsRed() throws {
        #expect(try redPixels(.plus(.deleteAccount), unread: 0) > 60)
        #expect(try redPixels(.plus(.settings), unread: 0) == 0)
    }

    /// No list style of the app's own and no card: the split gives the list the system's sidebar style.
    @Test func theListKeepsTheSystemsStyle() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Root/SidebarList.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(!text.contains("listLook") && !text.contains("listRowBackground"))
        #expect(!text.contains(/\n\s*\.badge\(/), "the count is legacy's red capsule")
    }
}
