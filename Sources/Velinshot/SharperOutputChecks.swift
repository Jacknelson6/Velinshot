import AppKit
import Carbon
import ImageIO
import VelinshotCore

/// PNG is the default save format (existing installs move once), JPEG and its quality stay in Settings,
/// and copies keep every pixel while telling other apps the on-screen point size.
enum SharperOutputChecks {
    static func run(directory:URL) throws -> Int {
        var count = 0
        func check(_ condition:@autoclosure ()->Bool,_ message:String) throws {
            guard condition() else { throw VelinshotError.invalidImage("Sharper output check failed: \(message)") };count += 1
        }
        func isolated(_ name:String) throws -> (UserDefaults,String) {
            let domain = "com.jacknelson.velinshot.sharper-output.\(name)."+UUID().uuidString
            guard let defaults = UserDefaults(suiteName:domain) else { throw VelinshotError.invalidImage("Cannot create isolated output preferences") }
            return (defaults,domain)
        }
        let (fresh,freshDomain) = try isolated("fresh")
        defer { fresh.removePersistentDomain(forName:freshDomain) }
        try check(!AppSettings(defaults:fresh).jpegByDefault,"a new install saves PNG by default")
        let (existing,existingDomain) = try isolated("existing")
        defer { existing.removePersistentDomain(forName:existingDomain) }
        existing.set(true,forKey:"jpegByDefault");existing.set(0.7,forKey:"quality")
        let migrated = AppSettings(defaults:existing)
        try check(!migrated.jpegByDefault,"an existing install that stored JPEG moves to PNG")
        try check(existing.bool(forKey:"migration.pngDefault.v1"),"the PNG move records that it ran")
        try check(abs(migrated.quality-0.7) < 0.0001,"the move keeps the stored JPEG quality")
        migrated.jpegByDefault = true
        try check(AppSettings(defaults:existing).jpegByDefault && AppSettings(defaults:existing).jpegByDefault,"the move runs once, so a later JPEG choice sticks")

        let preferences = AppSettings(defaults:fresh)
        let hyper = UInt32(cmdKey | optionKey | controlKey | shiftKey)
        preferences.captureShortcut = AppShortcut(keyCode:UInt32(kVK_F15),modifiers:hyper,key:"F15")
        preferences.quickCopyShortcut = AppShortcut(keyCode:UInt32(kVK_F14),modifiers:hyper,key:"F14")
        let shortcuts = GlobalShortcuts(preferences:preferences)
        let settings = SettingsController(shortcuts:shortcuts,preferences:preferences)
        defer { settings.close();shortcuts.suspend() }
        guard let root = settings.window?.contentView else { throw VelinshotError.invalidImage("Settings did not create a window") }
        func all(_ view:NSView)->[NSView] { [view]+view.subviews.flatMap(all) }
        guard let jpeg = all(root).first(where:{$0.identifier?.rawValue == "settings.jpeg-default"}) as? NSButton,
              let quality = all(root).first(where:{$0.identifier?.rawValue == "settings.jpeg-quality"}) as? NSSlider else { throw VelinshotError.invalidImage("Settings lost the JPEG option or its quality") }
        try check(jpeg.state == .off && !quality.isEnabled,"Settings shows PNG chosen, with JPEG quality waiting")
        jpeg.performClick(nil)
        try check(preferences.jpegByDefault && quality.isEnabled,"choosing JPEG in Settings sticks and enables its quality")
        quality.doubleValue = 0.6;_ = quality.sendAction(quality.action,to:quality.target)
        try check(abs(preferences.quality-0.6) < 0.0001,"the JPEG quality slider sets the saved quality")
        jpeg.performClick(nil)
        try check(!preferences.jpegByDefault && !quality.isEnabled,"turning JPEG off returns to PNG")

        // Clipboard: points are pixels divided by the capture scale; every pixel survives.
        let source = try DemoFixture.make()
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        func pasted() throws -> (CGSize,NSBitmapImageRep) {
            guard let image = NSImage(pasteboard:board),let bitmap = image.representations.compactMap({$0 as? NSBitmapImageRep}).first else { throw VelinshotError.invalidImage("Nothing readable was copied") }
            return (image.size,bitmap)
        }
        func samePixels(_ bitmap:NSBitmapImageRep,_ image:CGImage) -> Bool {
            let original = NSBitmapImageRep(cgImage:image)
            guard bitmap.pixelsWide == image.width,bitmap.pixelsHigh == image.height else { return false }
            return [(0,0),(image.width/2,image.height/3),(image.width-1,image.height-1),(image.width/5,image.height*4/5)].allSatisfy { x,y in
                guard let a = bitmap.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),let b = original.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { return false }
                return abs(a.redComponent-b.redComponent) < 0.01 && abs(a.greenComponent-b.greenComponent) < 0.01 && abs(a.blueComponent-b.blueComponent) < 0.01 && abs(a.alphaComponent-b.alphaComponent) < 0.01
            }
        }
        preferences.closeAfterCopy = false;preferences.sound = false
        let editor = EditorController(source:source,state:DemoFixture.style(),sourceScale:2,preferences:preferences,supportDirectory:directory.appendingPathComponent("Sharper output"))
        defer { editor.close() }
        editor.pasteboard = board
        editor.copyImage(original:true)
        var (size,bitmap) = try pasted()
        try check(size == CGSize(width:CGFloat(source.width)/2,height:CGFloat(source.height)/2),"a Retina original pastes at half its pixel size")
        try check(samePixels(bitmap,source),"the copied original keeps every pixel unchanged")
        let rendered = try editor.renderedImage()
        editor.copyImage()
        (size,bitmap) = try pasted()
        try check(size == CGSize(width:CGFloat(rendered.width)/2,height:CGFloat(rendered.height)/2),"a framed Retina copy pastes at its pixel size divided by the capture scale")
        try check(samePixels(bitmap,rendered),"the framed copy keeps every rendered pixel")
        editor.canvas.state.style.outputScale = 2
        let doubled = try editor.renderedImage()
        editor.copyImage()
        (size,bitmap) = try pasted()
        try check(doubled.width == rendered.width*2 && size == CGSize(width:CGFloat(doubled.width)/4,height:CGFloat(doubled.height)/4),"a 2x output adds density, not paste size: pixels divided by capture scale times output scale")
        try check(samePixels(bitmap,doubled),"the 2x output copy keeps every pixel")
        let plain = EditorController(source:source,state:DemoFixture.style(),preferences:preferences,supportDirectory:directory.appendingPathComponent("Sharper output plain"))
        defer { plain.close() }
        plain.pasteboard = board;plain.copyImage(original:true)
        (size,bitmap) = try pasted()
        try check(size == CGSize(width:source.width,height:source.height) && samePixels(bitmap,source),"an image of unknown scale pastes one point per pixel")

        // Quick copy: a file carrying Retina resolution keeps its scale through preparation.
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data,"public.png" as CFString,1,nil) else { throw VelinshotError.encodingFailed }
        CGImageDestinationAddImage(destination,source,[kCGImagePropertyDPIWidth:144,kCGImagePropertyDPIHeight:144] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw VelinshotError.encodingFailed }
        final class Box { var result:Result<PreparedDocument,Error>? }
        let box = Box(),finished = DispatchSemaphore(value:0)
        ImageWork.queue.async {
            box.result = Result { try DocumentPreparation.prepare(.encoded(data as Data),style:CanvasStyle(),title:"Retina file",quickCopy:true,ticket:ImageWorkTicket()) }
            finished.signal()
        }
        guard finished.wait(timeout:.now()+10) == .success,let prepared = try box.result?.get(),let output = prepared.quickCopyOutput else { throw VelinshotError.invalidImage("Quick copy preparation did not finish") }
        try check(prepared.scale == 2,"a 144 DPI file is prepared at Retina scale")
        let quickSize = ClipboardImage.pointSize(of:output,source:prepared.source,state:prepared.state,scale:prepared.scale)
        try check(ClipboardImage.write(output,pointSize:quickSize,to:board),"quick copy writes to the clipboard")
        (size,bitmap) = try pasted()
        try check(size == CGSize(width:CGFloat(output.width)/2,height:CGFloat(output.height)/2) && samePixels(bitmap,output),"quick copy pastes at its on-screen size with every pixel")
        return count
    }
}
