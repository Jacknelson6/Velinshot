import AppKit
import VelinshotCore

/// Keycap buttons and color wells redraw many times while a window resizes. Each redraw must reuse the
/// shared monospaced fonts: creating them fresh on every draw made CoreText throw after about 50 to 100
/// draws on macOS 26 and crashed Velinshot mid-resize.
enum KeycapFontChecks {
    static func run(directory:URL) throws -> Int {
        var count = 0
        func check(_ condition:@autoclosure ()->Bool,_ message:String) throws {
            guard condition() else { throw VelinshotError.invalidImage("Keycap font check failed: \(message)") };count += 1
        }
        try check(StudioFonts.keycap === StudioFonts.keycap && StudioFonts.keycap.pointSize == 10 && StudioFonts.keycap.isFixedPitch,"the keycap font is one shared fixed-pitch 10pt font")
        try check(StudioFonts.colorValue.pointSize == 11 && StudioFonts.prominentColorValue.pointSize == 12,"the color value fonts keep their 11pt and 12pt sizes")

        let button = StudioButton("Capture",symbol:"viewfinder",kind:.primary,shortcut:"⇧⌘2") {}
        let wide = StudioButton("Copy",kind:.secondary,shortcut:"⌃⌥⇧⌘F19") {}
        let well = StudioColorWell(frame:CGRect(x:0,y:0,width:120,height:32));well.color = .systemPink
        let prominent = StudioColorWell(frame:CGRect(x:0,y:0,width:140,height:40));prominent.prominentSample = true
        var drawn = 0
        // A live resize: widths change and every view redraws, far past the old failure point.
        for step in 0..<400 {
            autoreleasepool {
                for view in [button,wide,well,prominent] as [NSView] {
                    let width = view is StudioButton ? CGFloat(140+step%60) : view.frame.width
                    view.frame = CGRect(x:0,y:0,width:width,height:40)
                    guard let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { continue }
                    view.cacheDisplay(in:view.bounds,to:rep);drawn += 1
                }
            }
        }
        try check(drawn == 1600,"1,600 keycap and color-well redraws finish without a CoreText exception (\(drawn))")
        try check(button.intrinsicContentSize.width > wide.intrinsicContentSize.width-60 && wide.intrinsicContentSize.width > 100,"long shortcuts still widen their keycap")
        return count
    }
}
