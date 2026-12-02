import AppKit
import VelinshotCore

/// Memory after close: a closed Editor frees its source, preview and canvas; the last closed screenshot
/// lives on disk rather than in memory, reopens with its edits and true-size scale, and a newer close replaces it.
enum MemoryChecks {
    static func run(directory:URL) throws -> Int {
        var count = 0
        func check(_ condition:@autoclosure ()->Bool,_ message:String) throws {
            guard condition() else { throw VelinshotError.invalidImage("Memory check failed: \(message)") };count += 1
        }
        func settle(until condition:()->Bool) {
            let end = Date().addingTimeInterval(5)
            while !condition(),Date()<end { _ = RunLoop.main.run(mode:.default,before:Date().addingTimeInterval(0.01)) }
        }
        let domain = "com.jacknelson.velinshot.memory."+UUID().uuidString
        guard let defaults = UserDefaults(suiteName:domain) else { throw VelinshotError.invalidImage("Cannot create isolated memory preferences") }
        defer { defaults.removePersistentDomain(forName:domain) }
        let preferences = AppSettings(defaults:defaults)
        let support = directory.appendingPathComponent("Memory support",isDirectory:true)
        preferences.historyDirectory = support.appendingPathComponent("History",isDirectory:true)
        let delegate = AppDelegate(preferences:preferences,supportDirectory:support);delegate.presentsWindows = false
        let stored = support.appendingPathComponent("Last closed screenshot.velinshot")
        var edited = DemoFixture.style();edited.annotations = [Annotation(kind:.arrow,points:[CGPoint(x:20,y:20),CGPoint(x:120,y:80)])]

        var moved = edited;moved.annotations[0].points[1] = CGPoint(x:160,y:90)
        weak var editorProbe:EditorController?
        weak var canvasProbe:CanvasView?
        weak var sourceProbe:CGImage?
        try autoreleasepool {
            let source = try DemoFixture.make()
            delegate.present(source,state:edited,title:"Memory probe",preparedPreview:try ImageLoader.preview(image:source),scale:2)
            let editor = delegate.editors.last
            editorProbe = editor;canvasProbe = editor?.canvas;sourceProbe = source
            // An undoable edit, so the undo stack is part of what must let go.
            editor?.canvas.state = moved;editor?.canvas.onCommit?(edited,moved)
            try check(editor?.canUndo == true,"an edit made before closing is undoable")
            editor?.close()
        }
        try check(delegate.editors.isEmpty,"closing an Editor removes it from the app")
        settle { sourceProbe == nil && editorProbe == nil }
        try check(editorProbe == nil,"a closed Editor is freed rather than kept by a closure, observer or undo action")
        try check(canvasProbe == nil,"a closed Editor's canvas, preview and background proxy are freed")
        try check(sourceProbe == nil,"no full-resolution source stays in memory after its Editor closes")
        try check(FileManager.default.fileExists(atPath:stored.path) && delegate.canReopenClosed,"the closed screenshot is written to one file for Reopen")

        delegate.reopenClosed()
        settle { !delegate.editors.isEmpty }
        guard let reopened = delegate.editors.last else { throw VelinshotError.invalidImage("Reopen Closed Screenshot did not open an Editor") }
        try check(reopened.state == moved && reopened.sourceScale == 2 && reopened.window?.title == "Memory probe","Reopen restores the edits, title and true-size scale")
        let original = try DemoFixture.make()
        try check(reopened.source.width == original.width && reopened.source.height == original.height,"Reopen restores the full-resolution source")
        reopened.close()

        guard let small = original.cropping(to:CGRect(x:0,y:0,width:300,height:200)) else { throw VelinshotError.invalidImage("Cannot make a smaller screenshot") }
        delegate.present(small,state:EditState(),title:"Newer",preparedPreview:try ImageLoader.preview(image:small))
        delegate.editors.last?.close()
        delegate.reopenClosed()
        settle { !delegate.editors.isEmpty }
        try check(delegate.editors.last?.source.width == 300 && delegate.editors.last?.window?.title == "Newer","a newer close replaces the stored screenshot")
        delegate.editors.last?.close()
        return count
    }
}
