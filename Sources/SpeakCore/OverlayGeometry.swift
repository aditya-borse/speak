import CoreGraphics
import Foundation

public struct NotchGeometry: Equatable, Sendable {
    public static let fallbackWidth: CGFloat = 185
    public static let minimumVirtualHeight: CGFloat = 28

    public let closedWidth: CGFloat
    public let closedHeight: CGFloat
    public let hasPhysicalNotch: Bool

    public init(
        screenFrame: CGRect,
        visibleFrame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryLeftWidth: CGFloat?,
        auxiliaryRightWidth: CGFloat?
    ) {
        hasPhysicalNotch = safeAreaTop > 0
        closedHeight = safeAreaTop > 0
            ? safeAreaTop
            : max(Self.minimumVirtualHeight, screenFrame.maxY - visibleFrame.maxY)

        if safeAreaTop > 0, let left = auxiliaryLeftWidth, let right = auxiliaryRightWidth {
            let measured = screenFrame.width - left - right
            closedWidth = measured > 0 ? measured : Self.fallbackWidth
        } else {
            closedWidth = Self.fallbackWidth
        }
    }
}

public enum OverlayPlacement {
    public static let pillBottomGap: CGFloat = 6

    public static func notchPanelFrame(screenFrame: CGRect, canvas: CGSize) -> CGRect {
        CGRect(
            x: screenFrame.midX - canvas.width / 2,
            y: screenFrame.maxY - canvas.height,
            width: canvas.width,
            height: canvas.height
        )
    }

    public static func pillPanelFrame(visibleFrame: CGRect, canvas: CGSize, bottomInset: CGFloat) -> CGRect {
        CGRect(
            x: visibleFrame.midX - canvas.width / 2,
            y: visibleFrame.minY + pillBottomGap - bottomInset,
            width: canvas.width,
            height: canvas.height
        )
    }
}

public enum LiveTranscriptWindow {
    public static func tail(of text: String, step: Int = 1_500) -> String {
        let count = text.count
        guard step > 0, count > step * 2 else { return text }
        let dropped = (count / step - 1) * step
        let rest = text.dropFirst(dropped)
        guard let space = rest.prefix(80).firstIndex(where: \.isWhitespace) else { return String(rest) }
        return String(rest[rest.index(after: space)...])
    }
}
