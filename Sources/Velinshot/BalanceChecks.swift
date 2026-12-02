import AppKit
import VelinshotCore

enum BalanceChecks {
    static func run(directory:URL) throws -> Int {
        var count = 0
        func check(_ condition:@autoclosure ()->Bool,_ message:String) throws {
            guard condition() else { throw VelinshotError.invalidImage("Balance check failed: \(message)") };count += 1
        }
        // Uneven white margins: left 10, top 60, right 25, bottom 3 (top-left pixel space).
        guard let bitmap = CGContext(data:nil,width:200,height:150,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { throw VelinshotError.renderingFailed }
        bitmap.setFillColor(CGColor(srgbRed:1,green:1,blue:1,alpha:1));bitmap.fill(CGRect(x:0,y:0,width:200,height:150))
        bitmap.setFillColor(CGColor(srgbRed:0.1,green:0.2,blue:0.5,alpha:1));bitmap.fill(CGRect(x:10,y:3,width:165,height:87))
        guard let source = bitmap.makeImage() else { throw VelinshotError.renderingFailed }
        let expected = CGRect(x:8,y:58,width:169,height:91)
        try check(CanvasStyle().autoBalance,"Balance is on by default")
        let domain = "com.jacknelson.velinshot.balance."+UUID().uuidString
        guard let defaults = UserDefaults(suiteName:domain) else { throw VelinshotError.renderingFailed }
        defer { defaults.removePersistentDomain(forName:domain) }
        let preferences = AppSettings(defaults:defaults)
        preferences.style = CanvasStyle(padding:40,cornerRadius:0,shadow:0)
        let prepared = NewDocument.prepare(source:source,style:preferences.style)
        try check(prepared.state.crop == expected && prepared.state.style.autoBalance,"a new document trims every uneven margin")
        let editor = EditorController(source:source,state:prepared.state,preparedAnalysis:prepared.analysis,preferences:preferences,supportDirectory:directory.appendingPathComponent("Balance checks"))
        guard let window = editor.window,let root = window.contentView else { throw VelinshotError.renderingFailed }
        defer { window.close() }
        root.layoutSubtreeIfNeeded()
        func all(_ view:NSView)->[NSView] { [view]+view.subviews.flatMap(all) }
        guard let canvas = all(root).compactMap({$0 as? CanvasView}).first,
              let balance = all(root).compactMap({$0 as? NSButton}).first(where:{$0.title=="Auto balance"}) else { throw VelinshotError.invalidImage("Balance controls missing") }
        func waitFor(_ condition:()->Bool)->Bool {
            let end = Date().addingTimeInterval(2)
            while !condition(),Date()<end { _ = RunLoop.main.run(mode:.default,before:Date().addingTimeInterval(0.01)) }
            return condition()
        }
        func mouse(_ type:NSEvent.EventType,_ point:CGPoint) throws -> NSEvent {
            guard let event = NSEvent.mouseEvent(with:type,location:canvas.convert(point,to:nil),modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1) else { throw VelinshotError.renderingFailed };return event
        }
        canvas.tool = .crop
        let first = CGPoint(x:canvas.bounds.midX-30,y:canvas.bounds.midY-20),last = CGPoint(x:canvas.bounds.midX+30,y:canvas.bounds.midY+20)
        canvas.mouseDown(with:try mouse(.leftMouseDown,first));canvas.mouseDragged(with:try mouse(.leftMouseDragged,last));canvas.mouseUp(with:try mouse(.leftMouseUp,last))
        try check(canvas.state.crop != nil && canvas.state.crop != expected && !canvas.state.style.autoBalance,"a manual crop turns Balance off")
        try check(balance.state == .off,"the Auto balance control reflects the manual crop")
        balance.state = .on;_ = balance.sendAction(balance.action,to:balance.target)
        try check(waitFor{canvas.state.crop == expected && canvas.state.style.autoBalance},"turning Auto balance back on restores the balanced crop")
        balance.state = .off;_ = balance.sendAction(balance.action,to:balance.target)
        try check(canvas.state.crop == nil && !canvas.state.style.autoBalance,"turning Auto balance off shows the whole image")
        return count
    }
}
