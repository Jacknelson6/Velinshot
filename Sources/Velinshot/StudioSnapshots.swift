import AppKit
import VelinshotCore

/// Exports the real native view hierarchy using only our synthetic fixture.
/// No screen capture, user preference edits or user screenshots are involved.
enum StudioSnapshots {
    static func run(directory:URL) throws {
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let domain = "com.jacknelson.velinshot.studio-preview."+UUID().uuidString
        guard let defaults = UserDefaults(suiteName:domain) else { throw VelinshotError.renderingFailed }
        defer { defaults.removePersistentDomain(forName:domain) }
        let preferences = AppSettings(defaults:defaults)
        let source = try DemoFixture.make()
        var final = DemoFixture.style()
        final.style.autoInsetColor = true
        final.style.insetColor = AutoBeautify.suggestInsetColor(source:source,crop:final.crop)
        let proxy = try ImageLoader.preview(image:source)
        let framed = EditState(style:final.style)
        let sourceData = try ImageExporter.data(image:source,format:.png)
        try sourceData.write(to:directory.appendingPathComponent("source.png"),options:.atomic)
        try ImageExporter.data(image:CanvasRenderer.render(source:source,state:framed),format:.png).write(to:directory.appendingPathComponent("framed.png"),options:.atomic)
        try ImageExporter.data(image:CanvasRenderer.render(source:source,state:final),format:.png).write(to:directory.appendingPathComponent("finished.png"),options:.atomic)
        var records:[[String:Any]] = []
        for dark in [false,true] {
            for minimum in [false,true] {
                let size = minimum ? NSSize(width:820,height:560) : NSSize(width:950,height:650)
                let name = "editor-\(dark ? "dark" : "light")\(minimum ? "-minimum" : "")"
                let editor = EditorController(source:source,state:final,title:"Studio notes",preparedPreview:proxy,preferences:preferences,supportDirectory:directory.appendingPathComponent("isolated-support"))
                guard let window = editor.window,let root = window.contentView else { throw VelinshotError.renderingFailed }
                window.appearance = NSAppearance(named:dark ? .darkAqua : .aqua)
                window.setContentSize(size);root.layoutSubtreeIfNeeded()
                guard editor.canvas.bounds.width >= 500,editor.canvas.bounds.height >= 420 else { throw VelinshotError.invalidImage("The compact editor clipped its canvas.") }
                guard editor.frameControlsFit else { throw VelinshotError.invalidImage("The Frame inspector clipped Reset crop.") }
                try editor.canvas.prepareDocumentationSnapshot()
                let view = root.superview ?? root
                try write(view:view,to:directory.appendingPathComponent(name+".png"))
                records.append(["file":name+".png","appearance":dark ? "dark" : "light","windowWidth":size.width,"windowHeight":size.height,"canvasWidth":editor.canvas.bounds.width,"canvasHeight":editor.canvas.bounds.height,"source":"native AppKit view hierarchy with synthetic fixture"])
                editor.setAdvancedFrameExpanded(true);root.layoutSubtreeIfNeeded()
                try write(view:view,to:directory.appendingPathComponent(name+"-advanced-frame.png"))
                if minimum {
                    guard let border = findView(in:root,identifier:"borderWidth") else { throw VelinshotError.invalidImage("The expanded inspector is missing Border.") }
                    _ = border.scrollToVisible(border.bounds);root.layoutSubtreeIfNeeded()
                    try write(view:view,to:directory.appendingPathComponent(name+"-advanced-frame-bottom.png"))
                }
                editor.setAdvancedFrameExpanded(false);editor.showInspectorSection(0);root.layoutSubtreeIfNeeded()
                if !minimum {
                    editor.showInspectorSection(1);root.layoutSubtreeIfNeeded()
                    try write(view:view,to:directory.appendingPathComponent(name+"-backdrop.png"))
                    editor.showInspectorSection(2);root.layoutSubtreeIfNeeded()
                    try write(view:view,to:directory.appendingPathComponent(name+"-output.png"))
                    editor.setTool(.blur);root.layoutSubtreeIfNeeded()
                    try write(view:view,to:directory.appendingPathComponent(name+"-secondary-tool.png"))
                    editor.showInspectorSection(0);editor.setTool(.arrow);root.layoutSubtreeIfNeeded()
                    try write(view:view,to:directory.appendingPathComponent(name+"-markup.png"))
                    var margin = final;margin.style.inset = 12
                    margin.annotations.append(Annotation(kind:.arrow,points:[CGPoint(x:-40,y:CGFloat(source.height)*0.7),CGPoint(x:CGFloat(source.width)*0.25,y:-40)],color:RGBA(hex:"F05A6E"),lineWidth:8))
                    editor.canvas.state = margin
                    try editor.canvas.prepareDocumentationSnapshot();root.layoutSubtreeIfNeeded()
                    try write(view:view,to:directory.appendingPathComponent(name+"-margin.png"))
                    try ImageExporter.data(image:CanvasRenderer.render(source:source,state:margin),format:.png).write(to:directory.appendingPathComponent(name+"-margin-export.png"),options:.atomic)
                }
                editor.close()
            }
        }
        records += try renderHome(source:source,finished:final,preferences:preferences,directory:directory)
        records += try renderSettings(preferences:preferences,directory:directory)
        let provenance:[String:Any] = ["description":"Native UI rendered from the real app with a synthetic fixture. These are view exports, not live screen recordings.","drawingSymbolPoints":StudioMetrics.toolSymbol,"toolbarSymbolPoints":StudioMetrics.toolbarSymbol,"drawingTargetPoints":[StudioMetrics.toolTarget,StudioMetrics.toolTarget],"footerActionHeightPoints":StudioMetrics.controlHeight,"visibleToolEntries":8,"headerActionEntries":4,"advancedFrameInitiallyExpanded":false,"panelBorders":false,"layouts":records]
        try JSONSerialization.data(withJSONObject:provenance,options:[.prettyPrinted,.sortedKeys]).write(to:directory.appendingPathComponent("provenance.json"),options:.atomic)
        print("Native studio views exported to \(directory.path)")
    }
    /// Home with a few synthetic Recent screenshots in an isolated history folder.
    private static func renderHome(source:CGImage,finished:EditState,preferences:AppSettings,directory:URL) throws -> [[String:Any]] {
        let history = directory.appendingPathComponent("isolated-support/Home history",isDirectory:true)
        try? FileManager.default.removeItem(at:history)
        defer { try? FileManager.default.removeItem(at:history) }
        preferences.historyDirectory = history;preferences.historyEnabled = true
        let store = HistoryStore(directory:history),width = source.width,height = source.height
        let crops = [CGRect(x:0,y:0,width:width*3/5,height:height*3/4),CGRect(x:width/3,y:height/4,width:width*2/3,height:height/2),CGRect(x:width/4,y:0,width:width/3,height:height)]
        for crop in crops { if let image = source.cropping(to:crop) { try store.save(image:image,state:EditState(),scale:2) } }
        try store.save(image:CanvasRenderer.render(source:source,state:finished),state:EditState(),scale:2)
        try store.save(image:source,state:finished,scale:2)
        var records:[[String:Any]] = []
        for dark in [false,true] {
            let home = HomeController(preferences:preferences)
            guard let window = home.window,let root = window.contentView else { throw VelinshotError.renderingFailed }
            window.appearance = NSAppearance(named:dark ? .darkAqua : .aqua)
            window.setContentSize(NSSize(width:880,height:620));home.open();root.layoutSubtreeIfNeeded();home.collection.layoutSubtreeIfNeeded()
            let end = Date().addingTimeInterval(5)
            while home.loadedThumbnailCount < min(home.entries.count,home.collection.visibleItems().count) || home.loadedThumbnailCount == 0,Date()<end { _ = RunLoop.main.run(mode:.default,before:Date().addingTimeInterval(0.01)) }
            let name = "home-\(dark ? "dark" : "light")"
            try write(view:root.superview ?? root,to:directory.appendingPathComponent(name+".png"))
            records.append(["file":name+".png","appearance":dark ? "dark" : "light","windowWidth":880,"windowHeight":620,"recentScreenshots":home.entries.count,"source":"native AppKit view hierarchy with synthetic fixture"])
            home.close()
        }
        preferences.historyEnabled = false
        return records
    }
    /// Settings at its default size, exported as the whole scrolling page.
    private static func renderSettings(preferences:AppSettings,directory:URL) throws -> [[String:Any]] {
        let settings = SettingsController(shortcuts:GlobalShortcuts(preferences:preferences),preferences:preferences)
        defer { settings.close() }
        guard let window = settings.window,let root = window.contentView else { throw VelinshotError.renderingFailed }
        window.appearance = NSAppearance(named:.aqua);root.layoutSubtreeIfNeeded()
        guard let document = (root.subviews.first as? NSScrollView)?.documentView else { throw VelinshotError.renderingFailed }
        try write(view:document,to:directory.appendingPathComponent("settings-light.png"))
        return [["file":"settings-light.png","appearance":"light","windowWidth":root.bounds.width,"windowHeight":root.bounds.height,"documentHeight":document.bounds.height,"source":"native AppKit view hierarchy with isolated preferences, whole scrolling page"]]
    }
    private static func findView(in view:NSView,identifier:String) -> NSView? {
        if view.identifier?.rawValue == identifier { return view }
        return view.subviews.compactMap{findView(in:$0,identifier:identifier)}.first
    }
    private static func write(view:NSView,to url:URL) throws {
        view.layoutSubtreeIfNeeded()
        // Always 2x, like the Retina documentation images, whichever display this Mac has.
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(view.bounds.width*2),pixelsHigh:Int(view.bounds.height*2),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0) else { throw VelinshotError.renderingFailed }
        bitmap.size = view.bounds.size
        view.effectiveAppearance.performAsCurrentDrawingAppearance { view.cacheDisplay(in:view.bounds,to:bitmap) }
        guard let data = bitmap.representation(using:.png,properties:[:]) else { throw VelinshotError.encodingFailed }
        try data.write(to:url,options:.atomic)
    }
}
