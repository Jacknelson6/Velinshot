import AppKit
import VelinshotCore

/// The App icon section in Settings: Dark by default, Light and Tinted chosen from tiles, the running icon
/// following each choice, the choice persisting, and the Dock tile plug-in drawing it while the app is closed.
enum AppIconChecks {
    static func run(directory:URL) throws -> Int {
        var count = 0
        func check(_ condition:@autoclosure ()->Bool,_ message:String) throws {
            guard condition() else { throw VelinshotError.invalidImage("App icon check failed: \(message)") };count += 1
        }
        let domain = "com.jacknelson.velinshot.app-icon."+UUID().uuidString
        guard let defaults = UserDefaults(suiteName:domain) else { throw VelinshotError.invalidImage("Cannot create isolated App icon preferences") }
        let previousIcon = NSApp.applicationIconImage
        defer { defaults.removePersistentDomain(forName:domain);NSApp.applicationIconImage = previousIcon;NSApp.dockTile.contentView = nil }
        let preferences = AppSettings(defaults:defaults)
        try check(preferences.appIcon == .dark,"Dark is the default App icon")
        let images = AppIconChoice.allCases.map { $0.image() }
        try check(images.allSatisfy { $0 != nil },"every preset image ships in the app")
        /// The plate color in the icon's lower-left corner, inside the rounded edge.
        func plate(_ image:NSImage?) -> NSColor? {
            guard let image,let cg = image.cgImage(forProposedRect:nil,context:nil,hints:nil) else { return nil }
            let x = cg.width*20/100,y = cg.height*80/100
            return NSBitmapImageRep(cgImage:cg).colorAt(x:x,y:y)?.usingColorSpace(.sRGB)
        }
        let brightness = images.map { plate($0)?.brightnessComponent ?? -1 }
        try check(brightness[0] < 0.2 && brightness[1] > 0.9 && brightness[2] < 0.3 && plate(images[2])!.saturationComponent < 0.1,"Dark, Light and Tinted have their own plates (\(brightness))")

        let shortcuts = GlobalShortcuts(preferences:preferences)
        let settings = SettingsController(shortcuts:shortcuts,preferences:preferences)
        defer { settings.close();shortcuts.suspend() }
        guard let root = settings.window?.contentView else { throw VelinshotError.invalidImage("Settings did not create a window") }
        root.layoutSubtreeIfNeeded()
        func all(_ view:NSView)->[NSView] { [view]+view.subviews.flatMap(all) }
        let tiles = all(root).compactMap { $0 as? AppIconTile }
        try check(tiles.map(\.choice) == AppIconChoice.allCases,"Settings shows Dark, Light and Tinted tiles in order")
        try check(tiles.map(\.selected) == [true,false,false],"the Dark tile starts selected")
        try check(tiles.allSatisfy { $0.image != nil && $0.convert($0.bounds,to:root).maxX <= root.bounds.width },"every tile shows its icon inside the window")

        // A review image of the section, beside the other check artifacts.
        if let group = tiles.first?.superview,let rep = group.bitmapImageRepForCachingDisplay(in:group.bounds) {
            group.cacheDisplay(in:group.bounds,to:rep)
            try rep.representation(using:.png,properties:[:])?.write(to:directory.appendingPathComponent("app-icon-settings.png"))
        }
        var notified = 0
        let observer = DistributedNotificationCenter.default().addObserver(forName:AppIconChoice.distributedChange,object:nil,queue:.main) { _ in notified += 1 }
        defer { DistributedNotificationCenter.default().removeObserver(observer) }
        tiles[1].performClick(nil)
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.3))
        try check(preferences.appIcon == .light && tiles.map(\.selected) == [false,true,false],"choosing Light selects it")
        try check(AppSettings(defaults:defaults).appIcon == .light,"the choice persists across relaunch")
        try check(notified >= 1,"a choice tells the Dock plug-in to redraw")
        AppIconChoice.light.apply()
        try check(plate(NSApp.applicationIconImage)!.brightnessComponent > 0.9,"the running app shows the Light icon")

        defaults.set("sparkly",forKey:"appIcon")
        try check(preferences.appIcon == .dark,"an unknown stored icon falls back to Dark")
        tiles[0].performClick(nil)
        try check(defaults.object(forKey:"appIcon") == nil && preferences.appIcon == .dark,"choosing Dark clears the stored choice")

        // The Dock tile plug-in, loaded the way the Dock loads it, against these isolated preferences.
        guard let plugins = Bundle.main.builtInPlugInsURL,let bundle = Bundle(url:plugins.appendingPathComponent("VelinshotDock.docktileplugin")),
              let type = bundle.principalClass as? NSObject.Type else { throw VelinshotError.invalidImage("The Dock tile plug-in did not load") }
        let object = type.init()
        guard let plugin = object as? NSDockTilePlugIn else { throw VelinshotError.invalidImage("The Dock tile plug-in has the wrong principal class") }
        object.setValue(domain,forKey:"preferencesDomain")
        plugin.setDockTile(NSApp.dockTile)
        try check(NSApp.dockTile.contentView == nil,"the plug-in leaves the bundled Dark icon alone")
        defaults.set("tinted",forKey:"appIcon");defaults.synchronize()
        DistributedNotificationCenter.default().postNotificationName(AppIconChoice.distributedChange,object:nil,userInfo:nil,deliverImmediately:true)
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.3))
        let drawn = (NSApp.dockTile.contentView as? NSImageView)?.image
        try check(drawn != nil && plate(drawn)!.saturationComponent < 0.1 && plate(drawn)!.brightnessComponent < 0.3,"the plug-in draws the Tinted icon after a change")
        plugin.setDockTile(nil)
        return count
    }
}
