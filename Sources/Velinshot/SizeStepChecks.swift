import AppKit
import VelinshotCore

/// Pressing the arrow or text key again steps its Size step, resizes a selected mark undoably,
/// and sets the size of the next mark otherwise.
enum SizeStepChecks {
    static func run(directory:URL) throws -> Int {
        var count = 0
        func check(_ condition:@autoclosure ()->Bool,_ message:String) throws {
            guard condition() else { throw VelinshotError.invalidImage("Size step check failed: \(message)") };count += 1
        }
        let domain = "com.jacknelson.velinshot.size-steps."+UUID().uuidString
        guard let defaults = UserDefaults(suiteName:domain) else { throw VelinshotError.invalidImage("Cannot create isolated size step preferences") }
        defer { defaults.removePersistentDomain(forName:domain) }
        let preferences = AppSettings(defaults:defaults)
        let editor = EditorController(source:try DemoFixture.make(),state:DemoFixture.style(),preferences:preferences,supportDirectory:directory.appendingPathComponent("Size steps"))
        guard let window = editor.window as? EditorWindow else { throw VelinshotError.invalidImage("Editor did not create a native window") }
        defer { editor.close() }
        let canvas = editor.canvas
        window.setContentSize(CGSize(width:950,height:650));window.contentView?.layoutSubtreeIfNeeded()
        let undo = editor.windowWillReturnUndoManager(window);undo?.groupsByEvent = false
        /// One undo group per user edit, as the run loop would make for real key and mouse events.
        func grouped<T>(_ body:() throws -> T) rethrows -> T { undo?.beginUndoGrouping();defer { undo?.endUndoGrouping() };return try body() }
        func press(_ letter:String) -> Bool {
            guard let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,characters:letter,charactersIgnoringModifiers:letter,isARepeat:false,keyCode:0) else { return false }
            return window.onKey?(event) == true
        }
        func mouse(_ type:NSEvent.EventType,_ point:CGPoint) throws -> NSEvent {
            guard let event = NSEvent.mouseEvent(with:type,location:canvas.convert(point,to:nil),modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1) else { throw VelinshotError.invalidImage("Missing size step mouse event") };return event
        }
        func click(_ point:CGPoint) throws { canvas.mouseDown(with:try mouse(.leftMouseDown,point));canvas.mouseUp(with:try mouse(.leftMouseUp,point)) }

        // A first press picks the tool; repeat presses step and wrap.
        editor.setTool(.select)
        try check(press("1") && canvas.tool == .arrow && editor.sizeStep(for:.arrow) == .medium,"1 picks the arrow at its current Size step")
        try check(canvas.lineWidth == MarkupStyle.arrowWidth(.medium) && canvas.sizeLabelText == nil,"picking the arrow uses the Medium width and shows no size label")
        try check(press("1") && canvas.tool == .arrow && editor.sizeStep(for:.arrow) == .large,"pressing 1 again steps the arrow to Large")
        try check(canvas.lineWidth == MarkupStyle.arrowWidth(.large),"the next arrow uses the Large width")
        try check(canvas.sizeLabelText == "Arrow: Large","the transient label names the new size")
        try check(press("a") && editor.sizeStep(for:.arrow) == .small,"the other arrow key steps too, wrapping Large to Small")
        try check(canvas.sizeLabelText == "Arrow: Small","the label follows each step")
        try check(press("1") && editor.sizeStep(for:.arrow) == .medium,"Small steps to Medium")

        // Unselected: the step sets the width of the next arrow drawn.
        let start = CGPoint(x:canvas.bounds.midX-60,y:canvas.bounds.midY-30),end = CGPoint(x:canvas.bounds.midX+60,y:canvas.bounds.midY+30)
        try grouped { canvas.mouseDown(with:try mouse(.leftMouseDown,start));canvas.mouseDragged(with:try mouse(.leftMouseDragged,end));canvas.mouseUp(with:try mouse(.leftMouseUp,end)) }
        let arrowIndex = max(0,editor.state.annotations.count-1)
        try check(editor.state.annotations.last?.kind == .arrow && editor.state.annotations.last?.lineWidth == MarkupStyle.arrowWidth(.medium),"a new arrow is drawn at the current Size step")

        // A different tool's key just switches tools.
        try check(press("r") && canvas.tool == .rectangle && editor.sizeStep(for:.arrow) == .medium,"another tool key switches tools without stepping")
        try check(canvas.lineWidth == 6,"other tools keep their own stroke width")

        // Selected: the step resizes the arrow through the undoable edit.
        editor.setTool(.select)
        try click(CGPoint(x:(start.x+end.x)/2,y:(start.y+end.y)/2))
        try check(canvas.selectedAnnotation?.kind == .arrow,"clicking the arrow selects it")
        let annotations = editor.state.annotations.count
        try check(grouped { press("1") } && canvas.tool == .select,"pressing 1 with an arrow selected keeps the selection")
        try check(editor.state.annotations[arrowIndex].lineWidth == MarkupStyle.arrowWidth(.large),"the selected arrow steps to Large")
        try check(editor.state.annotations.count == annotations && canvas.selectedAnnotation?.lineWidth == MarkupStyle.arrowWidth(.large),"the step resizes in place")
        try check(canvas.sizeLabelText == "Arrow: Large","the label shows near the selected arrow")
        try check(grouped { press("1") } && editor.state.annotations[arrowIndex].lineWidth == MarkupStyle.arrowWidth(.small),"a selected arrow wraps from Large to Small")
        editor.undoEdit()
        try check(editor.state.annotations[arrowIndex].lineWidth == MarkupStyle.arrowWidth(.large),"undo restores the previous step")
        editor.undoEdit()
        try check(editor.state.annotations[arrowIndex].lineWidth == MarkupStyle.arrowWidth(.medium),"undo restores the original arrow width")

        // Text steps the same way, by 2 or T.
        editor.setTool(.select)
        try check(press("2") && canvas.tool == .text && canvas.fontSize == MarkupStyle.textSize(editor.sizeStep(for:.text)),"2 picks text at its current Size step")
        try check(press("2") && editor.sizeStep(for:.text) == .large && canvas.fontSize == MarkupStyle.textSize(.large),"pressing 2 again steps text to Large")
        try check(canvas.sizeLabelText == "Text: Large","the text label names the new size")
        try check(press("t") && editor.sizeStep(for:.text) == .small && canvas.fontSize == MarkupStyle.textSize(.small),"T steps text too, wrapping to Small")
        let origin = editor.state.annotations[arrowIndex].points[0]
        canvas.state.annotations.append(Annotation(kind:.text,points:[origin],text:"Size",fontSize:MarkupStyle.textSize(.medium)))
        let textIndex = editor.state.annotations.count-1
        editor.setTool(.select);try click(start)
        try check(canvas.selectedAnnotation?.kind == .text,"clicking the text selects it")
        try check(grouped { press("2") } && canvas.tool == .select && editor.state.annotations[textIndex].fontSize == MarkupStyle.textSize(.large),"pressing 2 with text selected steps it to Large")
        try check(editor.state.annotations[arrowIndex].lineWidth == MarkupStyle.arrowWidth(.medium),"a text step leaves the arrow alone")
        editor.undoEdit()
        try check(editor.state.annotations[textIndex].fontSize == MarkupStyle.textSize(.medium),"undo restores the text size")

        // A remapped arrow key steps the same way.
        var remapped = preferences.editorShortcuts;try remapped.assign(EditorKey("q"),to:.arrow,replacing:EditorKey("a"));preferences.editorShortcuts = remapped
        editor.setTool(.select)
        let before = editor.sizeStep(for:.arrow)
        try check(press("q") && canvas.tool == .arrow && editor.sizeStep(for:.arrow) == before,"a remapped arrow key picks the arrow")
        try check(press("q") && editor.sizeStep(for:.arrow) == before.next,"pressing the remapped key again steps the size")
        preferences.editorShortcuts = EditorShortcutMap()
        return count
    }
}
