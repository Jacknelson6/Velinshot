import AppKit
import CoreGraphics

public enum AutoBeautify {
    /// Selects a dominant visible edge palette color without mixing unrelated bins.
    /// Crop coordinates are in the original source's top-left pixel space.
    public static func suggestInsetColor(source: CGImage, crop: CGRect? = nil) -> RGBA {
        let white = RGBA(red: 1, green: 1, blue: 1)
        let visibleSource: CGImage
        if let crop {
            guard crop.origin.x.isFinite, crop.origin.y.isFinite,
                  crop.size.width.isFinite, crop.size.height.isFinite,
                  crop.size.width > 0, crop.size.height > 0, !crop.isInfinite else { return white }
            let bounds = CGRect(x: 0, y: 0, width: source.width, height: source.height)
            let clipped = crop.intersection(bounds).integral.intersection(bounds)
            guard !clipped.isNull, !clipped.isEmpty,
                  let image = source.cropping(to: clipped) else { return white }
            visibleSource = image
        } else {
            visibleSource = source
        }
        guard let sample = PixelSample(source: visibleSource, maximumDimension: 64) else { return white }

        struct Bin {
            var weight = 0
            var red = 0.0
            var green = 0.0
            var blue = 0.0
        }
        var bins: [UInt16: Bin] = [:]
        let band = max(1, min(sample.width, sample.height) / 8)
        func collect(edgesOnly: Bool) {
            for y in 0..<sample.height {
                for x in 0..<sample.width {
                    if edgesOnly && !(x < band || x >= sample.width - band ||
                                      y < band || y >= sample.height - band) { continue }
                    let pixel = sample.pixel(x: x, y: y)
                    let alpha = Int(pixel.3)
                    guard alpha >= 26 else { continue }
                    let red = min(1, max(0, Double(pixel.0) / Double(alpha)))
                    let green = min(1, max(0, Double(pixel.1) / Double(alpha)))
                    let blue = min(1, max(0, Double(pixel.2) / Double(alpha)))
                    func channel5(_ value: Double) -> UInt16 {
                        UInt16(min(255, max(0, Int((value * 255).rounded()))) >> 3)
                    }
                    let key = (channel5(red) << 10) | (channel5(green) << 5) | channel5(blue)
                    var bin = bins[key] ?? Bin()
                    bin.weight += alpha
                    bin.red += red * Double(alpha)
                    bin.green += green * Double(alpha)
                    bin.blue += blue * Double(alpha)
                    bins[key] = bin
                }
            }
        }
        collect(edgesOnly: true)
        if bins.isEmpty { collect(edgesOnly: false) }
        var winner = Bin()
        var winnerKey = UInt16.max
        for (key, bin) in bins {
            if bin.weight > winner.weight || (bin.weight == winner.weight && key < winnerKey) {
                winner = bin
                winnerKey = key
            }
        }
        guard winner.weight > 0 else { return white }
        let weight = Double(winner.weight)
        return RGBA(red: winner.red / weight, green: winner.green / weight,
                    blue: winner.blue / weight, alpha: 1)
    }

    public static func suggestColors(source: CGImage) -> (RGBA, RGBA) {
        guard let sample = PixelSample(source: source, maximumDimension: 64) else {
            return (RGBA(hex: "B7AEF8"), RGBA(hex: "E6E3FF"))
        }
        var red = 0.0, green = 0.0, blue = 0.0, weight = 0.0
        let edgeBand = max(1, min(sample.width, sample.height) / 8)
        for y in 0..<sample.height {
            for x in 0..<sample.width {
                // A fixed outer-eighth band reflects the screenshot's surround
                // instead of allowing a bright center element to dominate it.
                guard x < edgeBand || x >= sample.width - edgeBand ||
                      y < edgeBand || y >= sample.height - edgeBand else { continue }
                let pixel = sample.pixel(x: x, y: y)
                let alpha = Double(pixel.3) / 255
                guard alpha > 0.1 else { continue }
                red += Double(pixel.0) / max(1, Double(pixel.3)) * alpha
                green += Double(pixel.1) / max(1, Double(pixel.3)) * alpha
                blue += Double(pixel.2) / max(1, Double(pixel.3)) * alpha
                weight += alpha
            }
        }
        guard weight > 0 else { return (RGBA(hex: "B7AEF8"), RGBA(hex: "E6E3FF")) }
        let color = NSColor(srgbRed: red / weight, green: green / weight, blue: blue / weight, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        if saturation < 0.08 { hue = 0.68 }
        let first = NSColor(calibratedHue: hue, saturation: min(0.38, max(0.15, saturation * 0.65)), brightness: 0.90, alpha: 1)
        let second = NSColor(calibratedHue: (hue + 0.04).truncatingRemainder(dividingBy: 1),
                             saturation: min(0.16, max(0.06, saturation * 0.3)), brightness: 1, alpha: 1)
        return (RGBA(first), RGBA(second))
    }

    /// Balance: trims every flat margin band from each edge, then returns the
    /// crop that leaves an equal safety edge on every side so the renderer's
    /// symmetric padding centres the content. Nil means nothing to trim.
    ///
    /// Rules, all at source resolution:
    /// - A line (row or column across the full image) is margin when it is flat:
    ///   every pixel stays within 10 levels of a slowly adapting reference, so
    ///   compression noise and gentle gradients pass while a hairline or a dot fails.
    /// - Consecutive margin lines may drift by at most 3 levels on average, so a
    ///   full-width flat panel of another colour stops the trim instead of being eaten.
    /// - An opaque edge band is only trimmed when a perpendicular edge also has a
    ///   band. A margin frames content around a corner; a flat strip on one edge
    ///   only (a toolbar or title bar touching the edge) stays as content.
    /// - With a clear border, transparent pixels and soft dark shadow pixels are
    ///   margin, so a window capture centres on the window body.
    public static func contentBounds(source: CGImage) -> CGRect? {
        guard let sample = PixelSample(source: source) else { return nil }
        return sample.withPixels { balanceBounds(pixels: $0, width: sample.width, height: sample.height) }
    }

    static func balanceBounds(pixels p: UnsafePointer<UInt8>, width w: Int, height h: Int) -> CGRect? {
        // Premultiplied RGBA. Clear means transparent, or a shadow: alpha at most
        // 160 with an unpremultiplied colour no brighter than 48.
        func clear(_ o: Int) -> Bool {
            let a = Int(p[o + 3])
            if a < 8 { return true }
            return a <= 160 && Int(max(p[o], p[o + 1], p[o + 2])) * 255 <= 48 * a
        }
        let transparent = [0, (w - 1) * 4, (h - 1) * w * 4, ((h - 1) * w + w - 1) * 4].allSatisfy(clear)
        typealias Mean = (Int, Int, Int, Int)
        func flat(_ start: Int, _ count: Int, _ stride: Int) -> Mean? {
            if transparent {
                var o = start
                for _ in 0..<count { if !clear(o) { return nil }; o += stride }
                return (0, 0, 0, 0)
            }
            // Fixed-point (x8) exponential moving reference, alpha 1/8.
            var r = Int(p[start]) * 8, g = Int(p[start + 1]) * 8, b = Int(p[start + 2]) * 8, a = Int(p[start + 3]) * 8
            var sr = 0, sg = 0, sb = 0, sa = 0, o = start
            for _ in 0..<count {
                let pr = Int(p[o]), pg = Int(p[o + 1]), pb = Int(p[o + 2]), pa = Int(p[o + 3])
                if abs(pr * 8 - r) > 80 || abs(pg * 8 - g) > 80 || abs(pb * 8 - b) > 80 || abs(pa * 8 - a) > 80 { return nil }
                r += pr - (r >> 3); g += pg - (g >> 3); b += pb - (b >> 3); a += pa - (a >> 3)
                sr += pr; sg += pg; sb += pb; sa += pa; o += stride
            }
            return (sr / count, sg / count, sb / count, sa / count)
        }
        func band(_ lines: Int, _ line: (Int) -> Mean?) -> Int {
            var depth = 0, previous: Mean?
            while depth < lines, let mean = line(depth) {
                if let last = previous, max(abs(mean.0 - last.0), abs(mean.1 - last.1),
                                            abs(mean.2 - last.2), abs(mean.3 - last.3)) > 3 { break }
                previous = mean; depth += 1
            }
            return depth
        }
        let top = band(h) { flat($0 * w * 4, w, 4) }
        guard top < h else { return nil }
        let bottom = band(h) { flat((h - 1 - $0) * w * 4, w, 4) }
        let left = band(w) { flat($0 * 4, h, w * 4) }
        let right = band(w) { flat((w - 1 - $0) * 4, h, w * 4) }
        let vertical = left > 0 || right > 0, horizontal = top > 0 || bottom > 0
        let t = transparent || vertical ? top : 0, b = transparent || vertical ? bottom : 0
        let l = transparent || horizontal ? left : 0, r = transparent || horizontal ? right : 0
        guard t + b < h, l + r < w, t + b + l + r > 0 else { return nil }
        // An equal safety edge on every side keeps anti-aliasing and centring;
        // a side whose content touches the edge forces it to zero everywhere.
        let safety = min(2, t, b, l, r)
        return CGRect(x: l - safety, y: t - safety, width: w - r - l + safety * 2, height: h - b - t + safety * 2)
    }
}

struct PixelSample {
    let width: Int
    let height: Int
    private let context: CGContext
    private let storage: UnsafePointer<UInt8>

    // Materialize bytes only for consumers that explicitly need an owned copy.
    // Color and content analysis read the retained bitmap directly instead of
    // allocating a second full-size buffer for every capture.
    var bytes: [UInt8] {
        withExtendedLifetime(context) {
            Array(UnsafeBufferPointer(start: storage, count: width * height * 4))
        }
    }

    init?(source: CGImage, maximumDimension: Int? = nil) {
        let scale = maximumDimension.map { min(1, Double($0) / Double(max(source.width, source.height))) } ?? 1
        width = max(1, Int((Double(source.width) * scale).rounded()))
        height = max(1, Int((Double(source.height) * scale).rounded()))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else { return nil }
        self.context = context
        storage = UnsafePointer(data.assumingMemoryBound(to: UInt8.self))
    }

    func withPixels<Result>(_ body: (UnsafePointer<UInt8>) -> Result) -> Result {
        withExtendedLifetime(context) { body(storage) }
    }

    func pixel(x: Int, y: Int) -> (UInt8, UInt8, UInt8, UInt8) {
        // All callers traverse valid bitmap coordinates. The owning CGContext
        // stays alive through each read, including when a sample value is copied.
        withExtendedLifetime(context) {
            let offset = (y * width + x) * 4
            return (storage[offset], storage[offset + 1], storage[offset + 2], storage[offset + 3])
        }
    }
}
