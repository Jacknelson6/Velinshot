import Foundation
import CoreGraphics

/// Desktop points use AppKit's bottom-left origin. Capture sources use top-left points.
public enum CaptureGeometry {
    public struct Display: Equatable {
        public let id: UInt32
        public let frame: CGRect
        public let scale: CGFloat
        public init(id: UInt32, frame: CGRect, scale: CGFloat) {
            self.id = id; self.frame = frame; self.scale = scale
        }
    }
    public struct Part {
        public let displayID: UInt32
        /// Top-left points within the display. `width` and `height` are the pixel size to capture: the
        /// display's own native pixels, which equal `destinationRect`'s size when its scale is the plan's.
        public let sourceRect: CGRect
        public let destinationRect: CGRect
        public let width: Int
        public let height: Int
    }
    public struct Plan {
        public let width: Int
        public let height: Int
        public let scale: CGFloat
        public let parts: [Part]
    }
    public enum Failure: Error { case invalidRegion, noDisplay, tooLarge }

    public static func selection(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
               width: abs(end.x - start.x), height: abs(end.y - start.y))
    }
    public static func quartzPoint(_ point: CGPoint, primaryMaxY: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryMaxY - point.y)
    }
    public static func cocoaRect(_ rect: CGRect, primaryMaxY: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryMaxY - rect.maxY, width: rect.width, height: rect.height)
    }
    public static func plan(rect: CGRect, displays: [Display]) throws -> Plan {
        guard finite(rect), rect.width >= 1, rect.height >= 1,
              displays.allSatisfy({ finite($0.frame) && $0.scale.isFinite && $0.scale > 0 }) else {
            throw Failure.invalidRegion
        }
        let selected = displays.filter { $0.frame.intersects(rect) && !$0.frame.intersection(rect).isEmpty }
        guard !selected.isEmpty else { throw Failure.noDisplay }
        let scale = selected.map(\.scale).max() ?? 1
        let scaledWidth = (rect.width * scale).rounded(), scaledHeight = (rect.height * scale).rounded()
        guard scaledWidth <= 16384, scaledHeight <= 16384, scaledWidth * scaledHeight <= 40_000_000 else {
            throw Failure.tooLarge
        }
        let width = max(1, Int(scaledWidth)), height = max(1, Int(scaledHeight))
        // Every edge is snapped from the union's single rounding, so neighbours share an exact pixel edge
        // (no gap, no overlap) and the outer edges land on the canvas bounds.
        func edge(_ value: CGFloat, from origin: CGFloat, to end: CGFloat, limit: Int) -> CGFloat {
            if value <= origin { return 0 }
            if value >= end { return CGFloat(limit) }
            return min(CGFloat(limit), max(0, ((value - origin) * scale).rounded()))
        }
        let parts = selected.map { display -> Part in
            let part = display.frame.intersection(rect)
            let left = edge(part.minX, from: rect.minX, to: rect.maxX, limit: width)
            let right = edge(part.maxX, from: rect.minX, to: rect.maxX, limit: width)
            let bottom = edge(part.minY, from: rect.minY, to: rect.maxY, limit: height)
            let top = edge(part.maxY, from: rect.minY, to: rect.maxY, limit: height)
            let destination = CGRect(x: left, y: bottom, width: right - left, height: top - bottom)
            // A display at the output scale is copied 1:1; a lower-scale display is captured at its own
            // native pixels and enlarged by the compositor, never by ScreenCaptureKit.
            let native = display.scale == scale ? destination.size
                : CGSize(width: (part.width * display.scale).rounded(), height: (part.height * display.scale).rounded())
            return Part(displayID: display.id,
                        sourceRect: CGRect(x: part.minX - display.frame.minX,
                                           y: display.frame.maxY - part.maxY,
                                           width: part.width, height: part.height),
                        destinationRect: destination,
                        width: max(1, Int(native.width)), height: max(1, Int(native.height)))
        }
        return Plan(width: width, height: height, scale: scale, parts: parts)
    }
    private static func finite(_ rect: CGRect) -> Bool {
        [rect.origin.x, rect.origin.y, rect.width, rect.height].allSatisfy(\.isFinite)
    }
}
