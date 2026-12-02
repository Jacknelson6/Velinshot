import AppKit
import VelinshotCore

enum CaptureChecks {
    /// Hidden native overlays and session state only. Never requests screen access.
    static func run() throws -> Int {
        var count = 0
        func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
            guard condition() else { throw VelinshotError.invalidImage("Capture check failed: \(message)") }
            count += 1
        }
        // The old overlay inherited this false default, swallowing the first click on another screen.
        try check(!NSView().acceptsFirstMouse(for: nil), "diagnostic confirms native first-click activation default")
        let controller = CaptureController()
        for frame in [CGRect(x: 0, y: 0, width: 800, height: 600),
                      CGRect(x: -1440, y: 120, width: 1440, height: 900),
                      CGRect(x: 0, y: 1107, width: 1440, height: 900)] {
            let window = CaptureOverlayWindow(frame: frame, displayName: "Synthetic display", controller: controller)
            defer { window.close() }
            guard let view = window.contentView as? CaptureOverlayView else { throw VelinshotError.renderingFailed }
            try check(window.frame == frame, "overlay keeps exact global frame at \(frame.origin)")
            try check(!window.isVisible && !window.isKeyWindow, "geometry validation never fronts an overlay")
            try check(view.acceptsFirstMouse(for: nil), "inactive display overlay receives the first selection click")
            try check(view.acceptsFirstResponder && window.canBecomeKey, "each display can receive Escape and Space")
            try check(window.isKind(of: NSPanel.self) && window.styleMask.contains(.nonactivatingPanel), "capture joins full-screen apps without activating Velinshot")
            try check(!window.canBecomeMain, "selection never replaces the foreground app's main window")
            try check(!window.hidesOnDeactivate, "selection remains visible while the captured app is active")
            try check(view.needsPanelToBecomeKey, "nonactivating selection retains keyboard input after a mouse click")
            try check(window.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary]), "selection is available on desktop and full-screen Spaces")
            try check(window.sharingType == .none, "capture overlay is excluded from window sharing")
            let local = CGPoint(x: 120, y: 80)
            let global = window.convertPoint(toScreen: local)
            try check(global == CGPoint(x: frame.minX + 120, y: frame.minY + 80), "pointer events map through the originating overlay, including negative origins")
            try check(window.convertPoint(fromScreen: global) == local, "pointer coordinate conversion round trips")
        }
        var session = CaptureSession()
        guard let preparing = session.begin() else { throw VelinshotError.renderingFailed }
        try check(session.begin() == nil, "second start is rejected while permission/content is pending")
        try check(!session.commit(preparing), "capture cannot finish before selection starts")
        try check(session.end(preparing), "pending preparation can cancel")
        try check(!session.ready(preparing) && !session.end(preparing), "late preparation cannot resurrect overlays or deliver twice")
        guard let selecting = session.begin() else { throw VelinshotError.renderingFailed }
        try check(session.ready(selecting), "ready capture enters selection")
        try check(session.stage == .selecting && session.begin() == nil, "display capture waits in selection and rejects another start")
        try check(!session.end(preparing), "an old completion cannot end the new selection")
        try check(session.commit(selecting), "selection starts one in-flight capture")
        try check(!session.commit(selecting) && session.begin() == nil, "duplicate mouse-up cannot start a second capture")
        try check(session.end(selecting), "in-flight capture can finish or cancel")
        try check(!session.end(selecting) && session.stage == .idle, "completion and cursor cleanup have one owner")
        guard let disconnected = session.begin() else { throw VelinshotError.renderingFailed }
        try check(session.ready(disconnected) && session.end(disconnected), "display change can cancel selection")
        try check(!session.commit(disconnected), "disconnected selection cannot export partial pixels")
        try compositionChecks(check)
        return count
    }
    /// Mixed-scale composition: exact copies at the output scale, smooth enlargement below it, no seam.
    private static func compositionChecks(_ check: (@autoclosure () -> Bool, String) throws -> Void) throws {
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!, info = CGImageAlphaInfo.premultipliedLast.rawValue
        func context(_ width: Int, _ height: Int) throws -> CGContext {
            guard let made = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                       space: sRGB, bitmapInfo: info) else { throw VelinshotError.renderingFailed }
            return made
        }
        func bytes(_ made: CGContext) -> [UInt8] {
            Array(UnsafeBufferPointer(start: made.data!.assumingMemoryBound(to: UInt8.self), count: made.bytesPerRow * made.height))
        }
        let stripes = try context(4, 1), stripeBytes: [UInt8] = [0, 0, 0, 255, 255, 255, 255, 255, 0, 0, 0, 255, 255, 255, 255, 255]
        stripes.data!.copyMemory(from: stripeBytes, byteCount: stripeBytes.count)
        guard let stripeImage = stripes.makeImage() else { throw VelinshotError.renderingFailed }
        let copy = try context(4, 1)
        CaptureController.composite(stripeImage, into: copy, in: CGRect(x: 0, y: 0, width: 4, height: 1))
        try check(bytes(copy) == stripeBytes, "a part at the output scale is an exact native-pixel copy")
        let enlarged = try context(8, 1)
        CaptureController.composite(stripeImage, into: enlarged, in: CGRect(x: 0, y: 0, width: 8, height: 1))
        let reds = stride(from: 0, to: 32, by: 4).map { bytes(enlarged)[$0] }
        try check(reds.contains { $0 > 0 && $0 < 255 }, "a lower-scale part is enlarged smoothly, not by pixel doubling")
        let plan = try CaptureGeometry.plan(rect: CGRect(x: -33.3, y: 10.7, width: 70.45, height: 20.35),
                                            displays: [.init(id: 1, frame: CGRect(x: 0, y: 0, width: 200, height: 200), scale: 2),
                                                       .init(id: 2, frame: CGRect(x: -200, y: 0, width: 200, height: 200), scale: 1)])
        let canvas = try context(plan.width, plan.height)
        for part in plan.parts {
            let solid = try context(part.width, part.height)
            solid.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)); solid.fill(CGRect(x: 0, y: 0, width: part.width, height: part.height))
            guard let image = solid.makeImage() else { throw VelinshotError.renderingFailed }
            CaptureController.composite(image, into: canvas, in: part.destinationRect)
        }
        let pixels = bytes(canvas)
        try check(stride(from: 3, to: pixels.count, by: 4).allSatisfy { pixels[$0] == 255 }, "mixed-scale parts meet with no transparent seam")
    }
}
