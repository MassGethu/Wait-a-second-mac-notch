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

    /// A window frame of `size`, centred on the notch and flush with the top of the screen.
    public func windowFrame(size: CGSize, screenFrame: CGRect) -> CGRect {
        CGRect(x: (notch.midX - size.width / 2).rounded(), y: screenFrame.maxY - size.height,
               width: size.width, height: size.height)
    }
}
