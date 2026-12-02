import AppKit
import XCTest
@testable import VelinshotCore

final class MarkupStyleTests: XCTestCase {
    func testArrowIsOneFilledTaperedShapeWithSolidHead() throws {
        let output = try renderArrow(color: RGBA(hex: "FF0000"), background: (128, 128, 128, 255))
        // Fill runs along the shaft and through the head.
        for x in [30, 100, 150, 170] { XCTAssertTrue(isFill(pixel(output, x, 60)), "fill at \(x)") }
        // The shaft tapers from a narrow tail to wider near the head; the head is wider still.
        let tail = fillHeight(output, x: 30), neck = fillHeight(output, x: 125), head = fillHeight(output, x: 140)
        XCTAssertLessThan(tail, neck)
        XCTAssertLessThan(neck, head)
        XCTAssertGreaterThan(head, 18)
        // The head is solid: no background shows between its edges.
        for y in 48...72 { XCTAssertTrue(isFill(pixel(output, 140, y)), "solid head at \(y)") }
    }

    func testArrowHasWhiteOutlineOnDarkAndLightContent() throws {
        let output = try renderArrow(color: RGBA(hex: "FF0000"), background: (128, 128, 128, 255))
        let top = try XCTUnwrap(fillTop(output, x: 100))
        let outline = pixel(output, 100, top - 2)
        XCTAssertGreaterThan(outline.r, 235); XCTAssertGreaterThan(outline.g, 235); XCTAssertGreaterThan(outline.b, 235)
        // Behind the rounded tail too.
        let tail = pixel(output, 16, 60)
        XCTAssertGreaterThan(tail.g, 235)
    }

    func testArrowCastsSoftShadowBelowOnly() throws {
        let output = try renderArrow(color: RGBA(hex: "FF0000"), background: (255, 255, 255, 255))
        let top = try XCTUnwrap(fillTop(output, x: 100))
        let half = 60 - top
        let above = pixel(output, 100, 60 - half - 7), below = pixel(output, 100, 60 + half + 7)
        XCTAssertLessThan(Int(below.g), 245, "shadow under the arrow")
        XCTAssertLessThan(Int(below.g), Int(above.g))
        XCTAssertEqual(pixel(output, 100, 110), Pixel(255, 255, 255, 255))
    }

    func testColourChangesArrowFillButNotOutline() throws {
        let red = try renderArrow(color: RGBA(hex: "FF0000"), background: (128, 128, 128, 255))
        let blue = try renderArrow(color: RGBA(hex: "0000FF"), background: (128, 128, 128, 255))
        XCTAssertGreaterThan(pixel(blue, 100, 60).b, 240)
        XCTAssertLessThan(pixel(blue, 100, 60).r, 15)
        let top = try XCTUnwrap(fillTop(red, x: 100))
        XCTAssertEqual(pixel(red, 100, top - 2), pixel(blue, 100, top - 2))
        XCTAssertEqual(pixel(red, 16, 60), pixel(blue, 16, 60))
    }

    func testTextIsHeavyRedFillWithWhiteOutlineAndShadow() throws {
        let output = try renderText(color: MarkupStyle.defaultColor, background: (128, 128, 128, 255))
        let sample = try XCTUnwrap(PixelSample(source: output))
        var fill = 0, outline = 0, shadow = 0
        for y in 0..<sample.height {
            for x in 0..<sample.width {
                let p = sample.pixel(x: x, y: y)
                if p.0 > 200 && p.1 < 90 && p.2 < 90 { fill += 1 }
                if p.0 > 235 && p.1 > 235 && p.2 > 235 { outline += 1 }
                if p.0 < 118 && abs(Int(p.0) - Int(p.1)) < 6 && abs(Int(p.1) - Int(p.2)) < 6 { shadow += 1 }
            }
        }
        XCTAssertGreaterThan(fill, 400, "heavy fill")
        XCTAssertGreaterThan(outline, 150, "white outline")
        XCTAssertGreaterThan(shadow, 100, "soft shadow")
    }

    func testColourChangesTextFillButNotOutline() throws {
        let red = try renderText(color: RGBA(hex: "FF0000"), background: (128, 128, 128, 255))
        let blue = try renderText(color: RGBA(hex: "0000FF"), background: (128, 128, 128, 255))
        let first = try XCTUnwrap(PixelSample(source: red)), second = try XCTUnwrap(PixelSample(source: blue))
        var outlineChecked = 0, fillChanged = 0
        for y in 0..<first.height {
            for x in 0..<first.width {
                let a = first.pixel(x: x, y: y), b = second.pixel(x: x, y: y)
                if a.0 > 250 && a.1 > 250 && a.2 > 250 {
                    outlineChecked += 1
                    XCTAssertTrue(b.0 > 250 && b.1 > 250 && b.2 > 250, "outline stays white at \(x),\(y)")
                }
                if a.0 > 240 && a.2 < 15 && b.2 > 240 && b.0 < 15 { fillChanged += 1 }
            }
        }
        XCTAssertGreaterThan(outlineChecked, 100)
        XCTAssertGreaterThan(fillChanged, 300)
    }

    func testRenderedTextHasNoSelectionBox() throws {
        let output = try renderText(color: MarkupStyle.defaultColor, background: (255, 255, 255, 255))
        let size = MarkupStyle.textSize("Text goes here", fontSize: 40)
        let shadow = MarkupStyle.shadow(extent: MarkupStyle.textShadowExtent(fontSize: 40))
        let margin = CGFloat(MarkupStyle.textOutline(fontSize: 40) + shadow.offset + shadow.blur * 2 + 2)
        let painted = CGRect(x: 20, y: 30, width: size.width, height: size.height).insetBy(dx: -margin, dy: -margin)
        let sample = try XCTUnwrap(PixelSample(source: output))
        for y in 0..<sample.height {
            for x in 0..<sample.width where !painted.contains(CGPoint(x: x, y: y)) {
                let p = sample.pixel(x: x, y: y)
                XCTAssertTrue(p.0 == 255 && p.1 == 255 && p.2 == 255, "untouched outside text at \(x),\(y)")
            }
        }
    }

    func testDefaultAnnotationColourIsRed() {
        let annotation = Annotation(kind: .arrow, points: [.zero, CGPoint(x: 10, y: 10)])
        XCTAssertEqual(annotation.color, MarkupStyle.defaultColor)
        XCTAssertGreaterThan(annotation.color.red, 0.9)
        XCTAssertLessThan(annotation.color.green, 0.3)
        XCTAssertLessThan(annotation.color.blue, 0.3)
    }

    func testArrowProportionsScaleWithWidth() {
        let small = MarkupStyle.arrowPolygon(from: .zero, to: CGPoint(x: 400, y: 0), width: 5)
        let large = MarkupStyle.arrowPolygon(from: .zero, to: CGPoint(x: 400, y: 0), width: 10)
        XCTAssertEqual(small.map(\.y).max() ?? 0, 7.5)
        XCTAssertEqual(large.map(\.y).max() ?? 0, 15)
        XCTAssertEqual(400 - (small.first { $0.y == 7.5 }?.x ?? 0), 20)
        XCTAssertEqual(400 - (large.first { $0.y == 15 }?.x ?? 0), 40)
        // Chunky: the head base is three shaft widths and its length well over twice its half base.
        let neck = large.map(\.y).filter { $0 < 15 }.max() ?? 0
        XCTAssertEqual(15 / neck, 3)
        XCTAssertTrue(MarkupStyle.arrowPolygon(from: .zero, to: .zero, width: 5).isEmpty)
        XCTAssertGreaterThan(MarkupStyle.textSize("Size", fontSize: 48).width, MarkupStyle.textSize("Size", fontSize: 24).width)
    }

    func testSizeStepsWrapAndMapToDistinctSizes() {
        XCTAssertEqual(SizeStep.small.next, .medium)
        XCTAssertEqual(SizeStep.medium.next, .large)
        XCTAssertEqual(SizeStep.large.next, .small)
        XCTAssertEqual(SizeStep.allCases.map(\.title), ["Small", "Medium", "Large"])
        let widths = SizeStep.allCases.map(MarkupStyle.arrowWidth), fonts = SizeStep.allCases.map(MarkupStyle.textSize)
        XCTAssertEqual(widths, widths.sorted()); XCTAssertEqual(Set(widths).count, 3)
        XCTAssertEqual(fonts, fonts.sorted()); XCTAssertEqual(Set(fonts).count, 3)
        XCTAssertGreaterThan(widths[0], 9, "even Small has a thick shaft")
        XCTAssertEqual(SizeStep.nearest(6, in: MarkupStyle.arrowWidths), .small)
        XCTAssertEqual(SizeStep.nearest(19, in: MarkupStyle.arrowWidths), .medium)
        XCTAssertEqual(SizeStep.nearest(90, in: MarkupStyle.textSizes), .large)
    }

    func testRenderedSizeStepsGrowArrowAndText() throws {
        var arrowHeights: [Int] = [], textFill: [Int] = []
        for step in SizeStep.allCases {
            let source = makeImage(width: 420, height: 160) { _, _ in (128, 128, 128, 255) }
            var state = plainState()
            state.annotations = [Annotation(kind: .arrow, points: [CGPoint(x: 20, y: 80), CGPoint(x: 400, y: 80)], color: RGBA(hex: "FF0000"), lineWidth: MarkupStyle.arrowWidth(step))]
            arrowHeights.append(fillHeight(try CanvasRenderer.render(source: source, state: state), x: 300))
            state.annotations = [Annotation(kind: .text, points: [CGPoint(x: 10, y: 10)], text: "Size", fontSize: MarkupStyle.textSize(step))]
            let sample = try XCTUnwrap(PixelSample(source: try CanvasRenderer.render(source: source, state: state)))
            var fill = 0
            for y in 0..<sample.height { for x in 0..<sample.width { let p = sample.pixel(x: x, y: y); if p.0 > 200 && p.1 < 90 && p.2 < 90 { fill += 1 } } }
            textFill.append(fill)
        }
        XCTAssertLessThan(arrowHeights[0], arrowHeights[1]); XCTAssertLessThan(arrowHeights[1], arrowHeights[2])
        XCTAssertGreaterThan(arrowHeights[0], 9)
        XCTAssertLessThan(textFill[0], textFill[1]); XCTAssertLessThan(textFill[1], textFill[2])
    }

    private func renderArrow(color: RGBA, background: (UInt8, UInt8, UInt8, UInt8)) throws -> CGImage {
        let source = makeImage(width: 200, height: 120) { _, _ in background }
        var state = plainState()
        state.annotations = [Annotation(kind: .arrow, points: [CGPoint(x: 20, y: 60), CGPoint(x: 180, y: 60)], color: color, lineWidth: MarkupStyle.arrowWidth(.small))]
        return try CanvasRenderer.render(source: source, state: state)
    }

    private func renderText(color: RGBA, background: (UInt8, UInt8, UInt8, UInt8)) throws -> CGImage {
        let source = makeImage(width: 420, height: 120) { _, _ in background }
        var state = plainState()
        state.annotations = [Annotation(kind: .text, points: [CGPoint(x: 20, y: 30)], color: color, text: "Text goes here", fontSize: 40)]
        return try CanvasRenderer.render(source: source, state: state)
    }

    private func isFill(_ p: Pixel) -> Bool { p.r > 240 && p.g < 30 && p.b < 30 }

    private func fillHeight(_ image: CGImage, x: Int) -> Int {
        (0..<image.height).filter { isFill(pixel(image, x, $0)) }.count
    }

    /// First row above the horizontal arrow's centre line that is no longer fill.
    private func fillTop(_ image: CGImage, x: Int) -> Int? {
        stride(from: 60, through: 0, by: -1).first { !isFill(pixel(image, x, $0)) }
    }
}
