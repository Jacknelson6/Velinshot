import AppKit
import CoreGraphics

/// Bold arrow and text proportions shared by the renderer, the Editor and the
/// Windows port. Every measure derives from the annotation's width (arrow) or
/// font size (text), so Size steps only need to choose those two numbers.
public enum MarkupStyle {
    /// Default fill for new annotations. The colour well changes the fill only.
    public static let defaultColor = RGBA(hex: "FF3B30")
    /// The outline is always white, whatever the fill.
    public static let outlineColor = RGBA(hex: "FFFFFF")
    public static let shadowAlpha = 0.4

    /// Visible white outline thickness around an arrow of this width.
    public static func arrowOutline(width: Double) -> Double { max(2, width * 0.3) }
    /// Visible white outline thickness around text of this size.
    public static func textOutline(fontSize: Double) -> Double { max(1.5, fontSize * 0.08) }
    /// Drop shadow measured from an arrow width; text uses a sixth of its font size.
    public static func shadow(extent: Double) -> (offset: Double, blur: Double) {
        (max(1, extent * 0.35), max(2, extent * 1.2))
    }
    public static func textShadowExtent(fontSize: Double) -> Double { fontSize / 6 }

    /// Arrow widths for the Small, Medium and Large Size steps. The width is the
    /// shaft at its widest, just behind the head.
    public static let arrowWidths: [Double] = [12, 18, 26]
    /// Text font sizes for the Small, Medium and Large Size steps.
    public static let textSizes: [Double] = [36, 48, 72]
    public static func arrowWidth(_ step: SizeStep) -> Double { arrowWidths[step.rawValue] }
    public static func textSize(_ step: SizeStep) -> Double { textSizes[step.rawValue] }

    /// Head length and half base, and the tail half width, as multiples of the arrow width.
    /// The head base is three shaft widths; the shaft tapers to half its width at the tail.
    static let headLength = 4.0, headHalfWidth = 1.5, tailHalfWidth = 0.25

    /// One closed polygon: a rounded tail, a shaft widening towards the head and
    /// a solid triangular head ending at `to`. Short arrows shrink the head so it
    /// never exceeds 60% of the length. Empty when the arrow has no length.
    public static func arrowPolygon(from: CGPoint, to: CGPoint, width: Double) -> [CGPoint] {
        let w = min(512, max(0.5, width))
        let dx = Double(to.x - from.x), dy = Double(to.y - from.y)
        let length = (dx * dx + dy * dy).squareRoot()
        guard length >= 0.5 else { return [] }
        let ux = dx / length, uy = dy / length, nx = -uy, ny = ux
        let k = min(1, length * 0.6 / (w * headLength))
        let head = w * headLength * k, headHalf = w * headHalfWidth * k, neckHalf = w * 0.5 * k, tailHalf = min(w * tailHalfWidth, neckHalf)
        let bx = Double(to.x) - ux * head, by = Double(to.y) - uy * head
        let fx = Double(from.x), fy = Double(from.y)
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
        var points = [p(fx + nx * tailHalf, fy + ny * tailHalf), p(bx + nx * neckHalf, by + ny * neckHalf),
                      p(bx + nx * headHalf, by + ny * headHalf), p(Double(to.x), Double(to.y)),
                      p(bx - nx * headHalf, by - ny * headHalf), p(bx - nx * neckHalf, by - ny * neckHalf),
                      p(fx - nx * tailHalf, fy - ny * tailHalf)]
        // Round the tail with a half circle behind `from`, from the right side to the left.
        let theta = atan2(uy, ux)
        for i in 1..<8 {
            let angle = theta - .pi / 2 - .pi * Double(i) / 8
            points.append(p(fx + cos(angle) * tailHalf, fy + sin(angle) * tailHalf))
        }
        return points
    }

    public static func textFont(size: Double) -> NSFont {
        NSFont.systemFont(ofSize: CGFloat(min(512, max(6, size))), weight: .heavy)
    }

    /// Lines drawn for a text annotation, one per paragraph.
    public static func textLines(_ text: String) -> [String] {
        String(text.prefix(20_000)).components(separatedBy: .newlines)
    }

    public static func lineHeight(_ font: NSFont) -> CGFloat {
        let ct = font as CTFont
        return ceil(CTFontGetAscent(ct) + CTFontGetDescent(ct) + CTFontGetLeading(ct))
    }

    /// Fill extent of a text annotation from its top-left origin, before outline and shadow.
    public static func textSize(_ text: String, fontSize: Double) -> CGSize {
        let font = textFont(size: fontSize)
        let lines = textLines(text)
        let width = lines.map { line -> CGFloat in
            let attributed = NSAttributedString(string: line, attributes: [.font: font])
            return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attributed), nil, nil, nil))
        }.max() ?? 0
        return CGSize(width: ceil(width), height: lineHeight(font) * CGFloat(lines.count))
    }
}

/// One of three sizes an arrow or text can take, stepped by pressing the tool's key again.
public enum SizeStep: Int, CaseIterable, Equatable, Sendable {
    case small, medium, large
    public var title: String { ["Small", "Medium", "Large"][rawValue] }
    /// Small, Medium, Large, then back to Small.
    public var next: SizeStep { SizeStep(rawValue: (rawValue + 1) % SizeStep.allCases.count) ?? .small }
    /// The step whose size in `sizes` is nearest to `value`, so a custom size steps sensibly.
    public static func nearest(_ value: Double, in sizes: [Double]) -> SizeStep {
        let index = sizes.indices.min { abs(sizes[$0] - value) < abs(sizes[$1] - value) } ?? 1
        return SizeStep(rawValue: index) ?? .medium
    }
}
