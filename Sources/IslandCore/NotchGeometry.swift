import CoreGraphics

/// Where the camera notch is on a screen, in that screen's coordinates (origin bottom-left, as AppKit uses).
public struct NotchGeometry: Equatable, Sendable {
    /// The notch itself. Zero width on screens without one.
    public let notch: CGRect
    /// Height of the island's resting pill: the notch height, or a menu-bar-height pill without a notch.
    public let pillHeight: CGFloat

    public var hasNotch: Bool { notch.width > 0 }

    public static let fallbackHeight: CGFloat = 32

    /// - Parameters:
    ///   - frame: `NSScreen.frame`.
    ///   - safeAreaTop: `NSScreen.safeAreaInsets.top` (the notch height; 0 without a notch).
    ///   - leftArea / rightArea: `NSScreen.auxiliaryTopLeftArea` / `auxiliaryTopRightArea`, the menu-bar
    ///     strips either side of the notch. Notch width = screen width minus both strips.
    public init(frame: CGRect, safeAreaTop: CGFloat, leftArea: CGRect?, rightArea: CGRect?) {
        if safeAreaTop > 0, let left = leftArea, let right = rightArea {
            let width = max(0, frame.width - left.width - right.width)
            notch = CGRect(x: frame.minX + left.width, y: frame.maxY - safeAreaTop, width: width, height: safeAreaTop)
            pillHeight = safeAreaTop
        } else {
            notch = CGRect(x: frame.midX, y: frame.maxY, width: 0, height: 0)
            pillHeight = Self.fallbackHeight
        }
    }

    /// Visible island bounds in global AppKit coordinates. Both dimensions may change as widgets open.
    public func islandFrame(width: CGFloat, height: CGFloat, screenFrame: CGRect, offsetX: CGFloat = 0) -> CGRect {
        let size = CGSize(width: max(0, width), height: max(0, height))
        return CGRect(x: notch.midX + offsetX - size.width / 2, y: screenFrame.maxY - size.height,
                      width: size.width, height: size.height).intersection(screenFrame)
    }

    /// The cursor can report exactly the top edge when pushed against the display bezel.
    /// CGRect.contains excludes its maximum Y, which would collapse the notch at that position.
    public static func containsCursor(_ point: CGPoint, in rect: CGRect) -> Bool {
        !rect.isEmpty && point.x >= rect.minX && point.x < rect.maxX &&
            point.y >= rect.minY && point.y <= rect.maxY
    }

    /// A window frame of `size`, centred on the notch and flush with the top of the screen.
    public func windowFrame(size: CGSize, screenFrame: CGRect) -> CGRect {
        CGRect(x: notch.midX - size.width / 2, y: screenFrame.maxY - size.height,
               width: size.width, height: size.height)
    }

    /// Reserve room for both wings on an asymmetric or unusually small display.
    public func fittingWindowSize(_ preferred: CGSize, screenFrame: CGRect) -> CGSize {
        let availableWidth = 2 * min(notch.midX - screenFrame.minX, screenFrame.maxX - notch.midX)
        return CGSize(width: max(0, min(preferred.width, availableWidth)),
                      height: max(0, min(preferred.height, screenFrame.height)))
    }
}
