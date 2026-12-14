import CoreGraphics
import Testing
@testable import VTCore

// T09: panel luôn nằm trong visibleFrame, kể cả màn hình phụ có toạ độ âm.
@Suite struct PanelPlacementTests {
    let size = CGSize(width: 420, height: 300)
    let primary = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let secondary = CGRect(x: -1920, y: 200, width: 1920, height: 1055)

    @Test(arguments: [
        CGPoint(x: 700, y: 500), CGPoint(x: 1439, y: 874), CGPoint(x: 0, y: 0), CGPoint(x: 1439, y: 1), CGPoint(x: 1, y: 874),
    ])
    func staysInsidePrimary(anchor: CGPoint) {
        let frame = CGRect(origin: PanelPlacement.origin(size: size, anchor: anchor, visibleFrame: primary), size: size)
        #expect(primary.contains(frame))
    }

    @Test(arguments: [
        CGPoint(x: -1919, y: 201), CGPoint(x: -1, y: 1254), CGPoint(x: -1, y: 201), CGPoint(x: -1919, y: 1254), CGPoint(x: -900, y: 700),
    ])
    func staysInsideSecondaryWithNegativeOrigin(anchor: CGPoint) {
        let frame = CGRect(origin: PanelPlacement.origin(size: size, anchor: anchor, visibleFrame: secondary), size: size)
        #expect(secondary.contains(frame))
    }

    @Test func placesBelowRightOfAnchorWhenRoomAllows() {
        #expect(PanelPlacement.origin(size: size, anchor: CGPoint(x: 100, y: 800), visibleFrame: primary) == CGPoint(x: 112, y: 488))
    }

    @Test func oversizedPanelKeepsTopLeftVisible() {
        let big = CGSize(width: 2000, height: 1000)
        let origin = PanelPlacement.origin(size: big, anchor: CGPoint(x: 700, y: 500), visibleFrame: primary)
        #expect(origin.x == primary.minX)
        #expect(origin.y + big.height == primary.maxY)
    }

    @Test func centeredFallback() {
        #expect(PanelPlacement.centered(size: size, visibleFrame: primary) == CGPoint(x: 510, y: 287.5))
    }
}
