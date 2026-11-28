import CoreGraphics
import Testing
@testable import IslandCore

@Suite struct IslandHitRegionTests {
    let display = CGRect(x: -1600, y: 260, width: 1600, height: 1000)

    @Test func rowsShareTheHeaderCentreOnAnOffsetDisplay() {
        let geometry = NotchGeometry(frame: display, safeAreaTop: 32,
                                     leftArea: CGRect(x: -1600, y: 1228, width: 680, height: 32),
                                     rightArea: CGRect(x: -735, y: 1228, width: 735, height: 32))
        let region = geometry.islandFrame(width: 462, height: 197, screenFrame: display)
        #expect(region.midX == -827.5)
        #expect(region.maxY == 1260)
        #expect(region.minY == 1063)
        #expect(NotchGeometry.containsCursor(CGPoint(x: region.midX, y: region.maxY), in: region))
        #expect(!NotchGeometry.containsCursor(CGPoint(x: region.midX, y: region.maxY + 1), in: region))
        #expect(!NotchGeometry.containsCursor(CGPoint(x: region.midX, y: region.minY - 1), in: region))
    }

    @Test func hitAreaNeverExtendsOntoAnAdjacentScreen() {
        let geometry = NotchGeometry(frame: display, safeAreaTop: 0, leftArea: nil, rightArea: nil)
        #expect(geometry.islandFrame(width: 2000, height: 1300, screenFrame: display) == display)
        let empty = geometry.islandFrame(width: 0, height: 24, screenFrame: display)
        #expect(!NotchGeometry.containsCursor(CGPoint(x: display.midX, y: display.maxY), in: empty))
    }
}
