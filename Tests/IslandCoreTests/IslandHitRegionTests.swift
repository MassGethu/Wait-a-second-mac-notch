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

    @Test func smallAsymmetricDisplayRetainsSharedDrawingAndHitCentre() {
        let screen = CGRect(x: -450, y: 210, width: 450, height: 320)
        let geometry = NotchGeometry(frame: screen, safeAreaTop: 32,
                                     leftArea: CGRect(x: -450, y: 498, width: 75, height: 32),
                                     rightArea: CGRect(x: -210, y: 498, width: 210, height: 32))
        let size = geometry.fittingWindowSize(CGSize(width: 640, height: 360), screenFrame: screen)
        let window = geometry.windowFrame(size: size, screenFrame: screen)
        let hitArea = geometry.islandFrame(width: size.width - 12, height: 130, screenFrame: screen)
        #expect(size == CGSize(width: 315, height: 320))
        #expect(screen.contains(window))
        #expect(window.midX == hitArea.midX)
    }

    @Test func rightOffsetMovesHitRegionWithoutMovingTheNotch() {
        let geometry = NotchGeometry(frame: display, safeAreaTop: 0, leftArea: nil, rightArea: nil)
        let window = geometry.windowFrame(size: CGSize(width: 1110, height: 520), screenFrame: display)
        let centered = geometry.islandFrame(width: 920, height: 250, screenFrame: display)
        let shifted = geometry.islandFrame(width: 920, height: 250, screenFrame: display, offsetX: 78)
        #expect(shifted == centered.offsetBy(dx: 78, dy: 0))
        #expect(window.contains(shifted))
        #expect(NotchGeometry.containsCursor(CGPoint(x: geometry.notch.midX, y: display.maxY), in: shifted))
        #expect(!NotchGeometry.containsCursor(CGPoint(x: centered.minX + 1, y: centered.midY), in: shifted))
        #expect(NotchGeometry.containsCursor(CGPoint(x: shifted.maxX - 1, y: shifted.midY), in: shifted))
    }
}
