import AppKit
import XCTest
@testable import VelinshotCore

final class BalanceDifferentialTests: XCTestCase {
    func testBoundarySeekingMatchesBruteForceFor600SeededFixtures() {
        for seed in 0..<600 {
            let width = 1 + seed % 41, height = 1 + seed * 17 % 37, mode = seed % 11
            var random = UInt32(seed + 1)
            let source = makeImage(width: width, height: height) { x,y in
                random = random &* 1664525 &+ 1013904223
                let corner = (x == 0 || x == width-1) && (y == 0 || y == height-1)
                let transparent = mode == 6 || mode == 9
                let background: (UInt8,UInt8,UInt8,UInt8) = transparent ? (0,0,0,0) : (245,245,245,255)
                if mode == 7 && x == 0 && y == 0 { return (255,0,0,255) }
                if corner || mode == 0 { return background }
                switch mode {
                case 1: return x > width/4 && x < width*3/4 && y > height/4 && y < height*3/4 ? (0,0,0,255) : background
                case 2: return x == width/2 && y == height/2 ? (0,0,0,255) : background
                case 3: return x == width/2 ? (0,0,0,255) : background
                case 4: return y == height/2 ? (0,0,0,255) : background
                case 5:
                    let value = UInt8(230 + random % 26); return (value,value,value,255)
                case 6:
                    let alpha = UInt8([0,7,8,9,128,255][Int(random % 6)]); return (alpha,0,0,alpha)
                case 8: return y == height/3 ? (200,200,200,255) : x == width/2 && y == height*2/3 ? (0,0,0,255) : background
                case 9:
                    let body = x > width/3 && x < width*2/3 && y > height/3 && y < height*2/3
                    return body ? (240,240,240,255) : (0,0,0,UInt8(random % 200))
                default: return random % 7 == 0 ? (0,0,0,255) : background
                }
            }
            XCTAssertEqual(AutoBeautify.contentBounds(source: source), bruteForceBounds(source), "seed \(seed), \(width)x\(height)")
        }
    }

    func testEverySinglePixelPositionMatchesBruteForceWithOpaqueAndAlphaBorders() {
        for transparent in [false,true] {
            for markY in 0..<11 {
                for markX in 0..<13 {
                    let source = makeImage(width:13,height:11) { x,y in
                        if x == markX && y == markY { return (0,0,0,255) }
                        return transparent ? (0,0,0,0) : (255,255,255,255)
                    }
                    XCTAssertEqual(AutoBeautify.contentBounds(source:source),bruteForceBounds(source),"single pixel \(markX),\(markY)")
                }
            }
        }
    }

    func testUnevenFlatMarginsAreTrimmedFullyWithAnEqualSafetyEdge() {
        // Margins left 10, top 60, right 25, bottom 3 on a 200x150 white screenshot.
        let source = makeImage(width: 200, height: 150) { x, y in
            guard x >= 10 && x < 175 && y >= 60 && y < 147 else { return (255, 255, 255, 255) }
            return (x + y) % 9 == 0 ? (20, 20, 20, 255) : (90, 120, 200, 255)
        }
        XCTAssertEqual(AutoBeautify.contentBounds(source: source), CGRect(x: 8, y: 58, width: 169, height: 91))
    }

    func testNoisyJPEGMarginsAreTrimmedToTheContent() throws {
        var random = UInt32(7)
        let content = CGRect(x: 37, y: 29, width: 83, height: 61)
        let raw = makeImage(width: 160, height: 120) { x, y in
            random = random &* 1664525 &+ 1013904223
            if content.contains(CGPoint(x: x, y: y)) { return x % 6 < 3 ? (30, 30, 30, 255) : (200, 60, 60, 255) }
            let value = UInt8(246 + Int(random >> 24) % 9)
            return (value, value, value, 255)
        }
        let jpeg = try ImageLoader.load(data: ImageExporter.data(image: raw, format: .jpeg, quality: 0.7))
        let bounds = try XCTUnwrap(AutoBeautify.contentBounds(source: jpeg))
        XCTAssertTrue(bounds.contains(content), "\(bounds) must keep every content pixel")
        // Subsampled JPEG chroma rings up to the 16-pixel block holding the content edge.
        XCTAssertLessThanOrEqual(content.minX - bounds.minX, 16)
        XCTAssertLessThanOrEqual(content.minY - bounds.minY, 16)
        XCTAssertLessThanOrEqual(bounds.maxX - content.maxX, 16)
        XCTAssertLessThanOrEqual(bounds.maxY - content.maxY, 16)
    }

    func testSubtleGradientMarginIsTrimmedLikeAFlatOne() {
        let source = makeImage(width: 180, height: 140) { x, y in
            if x >= 50 && x < 120 && y >= 40 && y < 100 { return (0, 0, 0, 255) }
            let value = UInt8(236 + y / 10)
            return (value, value, value, 255)
        }
        XCTAssertEqual(AutoBeautify.contentBounds(source: source), CGRect(x: 48, y: 38, width: 74, height: 64))
    }

    func testContentTouchingAnEdgeKeepsEveryPixel() {
        let source = makeImage(width: 120, height: 100) { x, y in
            x < 80 && y >= 20 && y < 70 ? (UInt8(x * 3), 40, 90, 255) : (255, 255, 255, 255)
        }
        XCTAssertEqual(AutoBeautify.contentBounds(source: source), CGRect(x: 0, y: 20, width: 80, height: 50))
    }

    func testWindowShadowCountsAsMarginAndTheBodyIsKept() {
        // A window body with a soft black shadow offset downward, as a macOS
        // window screenshot taken with its shadow: 30 above, 40 beside, 50 below.
        let body = CGRect(x: 40, y: 30, width: 160, height: 120)
        let source = makeImage(width: 240, height: 200) { x, y in
            if body.contains(CGPoint(x: x, y: y)) { return y < 52 ? (210, 210, 214, 255) : x % 11 == 0 ? (0, 0, 0, 255) : (250, 250, 250, 255) }
            let dx = max(0, max(Int(body.minX) - x, x - Int(body.maxX) + 1))
            let dy = max(0, max(Int(body.minY) + 10 - y, y - Int(body.maxY) - 9))
            let alpha = UInt8(max(0, 140 - 4 * max(dx, dy)))
            return (0, 0, 0, alpha)
        }
        XCTAssertEqual(AutoBeautify.contentBounds(source: source), body.insetBy(dx: -2, dy: -2))
        let marked = makeImage(width: 240, height: 200) { x, y in
            if body.contains(CGPoint(x: x, y: y)) { return (250, 250, 250, 255) }
            if x >= 8 && x < 12 && y >= 8 && y < 12 { return (100, 0, 0, 100) }
            return (0, 0, 0, 0)
        }
        let kept = AutoBeautify.contentBounds(source: marked) ?? CGRect(x: 0, y: 0, width: 240, height: 200)
        XCTAssertTrue(kept.contains(CGRect(x: 8, y: 8, width: 4, height: 4)), "a translucent coloured mark is content, not shadow")
    }

    func testFullWidthFlatPanelIsNeverEaten() {
        // A grey panel spanning the content width inside a white frame stops the trim.
        let framed = makeImage(width: 200, height: 160) { x, y in
            guard x >= 20 && x < 180 else { return (255, 255, 255, 255) }
            if y >= 30 && y < 60 { return (200, 200, 200, 255) }
            if y >= 70 && y < 130 { return (0, 0, 0, 255) }
            return (255, 255, 255, 255)
        }
        XCTAssertEqual(AutoBeautify.contentBounds(source: framed), CGRect(x: 18, y: 28, width: 164, height: 104))
        // A flat panel spanning the whole image width below a white strip is a
        // different colour from the strip, so the step rule keeps it.
        let spanning = makeImage(width: 200, height: 160) { x, y in
            if y >= 20 && y < 50 { return (200, 200, 200, 255) }
            if y >= 70 && y < 130 && x >= 40 && x < 160 { return (0, 0, 0, 255) }
            return (255, 255, 255, 255)
        }
        let kept = AutoBeautify.contentBounds(source: spanning) ?? CGRect(x: 0, y: 0, width: 200, height: 160)
        XCTAssertTrue(kept.contains(CGRect(x: 0, y: 20, width: 200, height: 30)))
        // A title bar touching the top edge has no margin beside it: it is content.
        let titled = makeImage(width: 200, height: 160) { x, y in
            y < 24 ? (60, 60, 66, 255) : (x * 7 + y * 3) % 5 == 0 ? (0, 0, 0, 255) : (240, 240, 240, 255)
        }
        XCTAssertNil(AutoBeautify.contentBounds(source: titled))
    }

    func testLargeImageBalanceStaysWithinThePreparationBudget() throws {
        // docs/PERFORMANCE.md records 8.85 MP preparation (decode plus balance)
        // at 95.5 ms median in release. Balance alone measures about 26 ms there
        // and about 0.85 s in an unoptimized test build on an M2 (main: 1.33 s).
        // Shared CI runners are up to ten times slower, so this wall-clock guard
        // only catches a pathological slowdown; the real numbers live in that doc.
        let width = 3840, height = 2304
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 500, y: 350, width: 2500, height: 1400))
        let source = try XCTUnwrap(context.makeImage())
        let started = ProcessInfo.processInfo.systemUptime
        let bounds = AutoBeautify.contentBounds(source: source)
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        XCTAssertEqual(bounds, CGRect(x: 498, y: 552, width: 2504, height: 1404))
        XCTAssertLessThan(elapsed, 30, "balance took \(elapsed) s on 8.85 MP")
    }
}

// An independent brute-force oracle for the Balance rules: it classifies every
// row and column of an owned byte copy before choosing bands, where production
// seeks each band edge in the retained bitmap and stops at the first content line.
private func bruteForceBounds(_ source: CGImage) -> CGRect? {
    guard let sample = PixelSample(source:source) else { return nil }
    let bytes = sample.bytes, width = sample.width, height = sample.height
    func value(_ x:Int,_ y:Int)->[Int] { let index = (y*width+x)*4;return (0..<4).map{Int(bytes[index+$0])} }
    func isClear(_ v:[Int])->Bool { v[3] < 8 || (v[3] <= 160 && v[0..<3].max()!*255 <= 48*v[3]) }
    let transparent = [value(0,0),value(width-1,0),value(0,height-1),value(width-1,height-1)].allSatisfy(isClear)
    func mean(_ line:[[Int]])->[Int]? {
        if transparent { return line.allSatisfy(isClear) ? [0,0,0,0] : nil }
        var reference = line[0].map{$0*8}
        for v in line {
            for c in 0..<4 {
                if abs(v[c]*8-reference[c]) > 80 { return nil }
                reference[c] += v[c]-reference[c]/8
            }
        }
        return (0..<4).map{c in line.map{$0[c]}.reduce(0,+)/line.count}
    }
    let rows = (0..<height).map{y in mean((0..<width).map{value($0,y)})}
    let columns = (0..<width).map{x in mean((0..<height).map{value(x,$0)})}
    func depth(_ lines:[[Int]?])->Int {
        var count = 0
        for (index,line) in lines.enumerated() {
            guard let line else { break }
            if index > 0, let previous = lines[index-1], zip(line,previous).contains(where:{abs($0-$1) > 3}) { break }
            count += 1
        }
        return count
    }
    let top = depth(rows),bottom = depth(Array(rows.reversed())),left = depth(columns),right = depth(Array(columns.reversed()))
    guard top < height else { return nil }
    let t = transparent || left+right > 0 ? top : 0,b = transparent || left+right > 0 ? bottom : 0
    let l = transparent || top+bottom > 0 ? left : 0,r = transparent || top+bottom > 0 ? right : 0
    guard t+b < height,l+r < width,t+b+l+r > 0 else { return nil }
    let s = [2,t,b,l,r].min()!
    return CGRect(x:l-s,y:t-s,width:width-l-r+2*s,height:height-t-b+2*s)
}
