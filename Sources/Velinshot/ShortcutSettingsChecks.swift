import AppKit
import Carbon
import VelinshotCore

/// The Shortcuts section in Settings: Global then Editor rows, clash Swap or Cancel, fixed keys refused,
/// one Restore defaults, and open Editors following every change.
enum ShortcutSettingsChecks {
    static func run(directory:URL) throws -> Int {
        var count = 0
        func check(_ condition:@autoclosure ()->Bool,_ message:String) throws {
            guard condition() else { throw VelinshotError.invalidImage("Shortcut settings check failed: \(message)") };count += 1
        }
        let domain = "com.jacknelson.velinshot.shortcut-settings."+UUID().uuidString
        guard let defaults = UserDefaults(suiteName:domain) else { throw VelinshotError.invalidImage("Cannot create isolated shortcut preferences") }
        defer { defaults.removePersistentDomain(forName:domain) }
        let preferences = AppSettings(defaults:defaults)
        let hyper = UInt32(cmdKey | optionKey | controlKey | shiftKey)
        preferences.captureShortcut = AppShortcut(keyCode:UInt32(kVK_F17),modifiers:hyper,key:"F17")
        preferences.quickCopyShortcut = AppShortcut(keyCode:UInt32(kVK_F16),modifiers:hyper,key:"F16")
        let shortcuts = GlobalShortcuts(preferences:preferences)
        defer { shortcuts.suspend() }
        let settings = SettingsController(shortcuts:shortcuts,preferences:preferences)
        let editor = EditorController(source:try DemoFixture.make(),state:DemoFixture.style(),preferences:preferences,supportDirectory:directory.appendingPathComponent("Shortcut settings"))
        defer { editor.close();settings.close() }
        guard let root = settings.window?.contentView,let editorWindow = editor.window as? EditorWindow,let editorRoot = editorWindow.contentView else { throw VelinshotError.invalidImage("Settings or Editor did not create a window") }
        root.layoutSubtreeIfNeeded()
        func all(_ view:NSView)->[NSView] { [view]+view.subviews.flatMap(all) }
        func identified(_ value:String)->NSView? { all(root).first{$0.identifier?.rawValue == value} }
        func recorder(_ action:EditorAction) throws -> KeyRecorder {
            guard let recorder = identified("shortcut.editor.\(action.rawValue)") as? KeyRecorder else { throw VelinshotError.invalidImage("Missing Editor shortcut row for \(action.name)") };return recorder
        }
        func notice(_ action:EditorAction) throws -> NSStackView {
            guard let notice = identified("shortcut.notice.\(action.rawValue)") as? NSStackView else { throw VelinshotError.invalidImage("Missing shortcut notice for \(action.name)") };return notice
        }
        func button(_ title:String,in view:NSView) -> NSButton? { all(view).compactMap{$0 as? NSButton}.first{$0.title == title && !$0.isHidden} }
        func text(_ view:NSView) -> String { all(view).compactMap{($0 as? NSTextField)?.stringValue}.joined(separator:" ") }
        func key(_ character:String,_ flags:NSEvent.ModifierFlags = [],code:UInt16 = 0) throws -> NSEvent {
            guard let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,windowNumber:0,context:nil,characters:character,charactersIgnoringModifiers:character,isARepeat:false,keyCode:code) else { throw VelinshotError.invalidImage("Missing shortcut key event") };return event
        }
        func record(_ recorder:KeyRecorder,_ event:NSEvent) { recorder.performClick(nil);recorder.receive(event) }
        func settle() { RunLoop.main.run(until:Date(timeIntervalSinceNow:0.02)) }
        func arrowTip() -> String? { all(editorRoot).compactMap{$0 as? StudioButton}.first{$0.accessibilityLabel()?.hasPrefix("Arrow") == true}?.toolTip }

        guard let capture = identified("shortcut.global.capture") as? ShortcutRecorder,let quickCopy = identified("shortcut.global.quick-copy") as? ShortcutRecorder,
              let restore = identified("shortcut.restore-defaults") as? NSButton else { throw VelinshotError.invalidImage("Shortcuts section is missing a Global row or Restore defaults") }
        let rows = try EditorAction.allCases.map(recorder)
        try check(rows.count == 14,"every remappable Editor action has a recorder row")
        let top = { (view:NSView) in view.convert(view.bounds,to:nil).maxY }
        try check(top(capture) > top(quickCopy) && rows.allSatisfy { top(quickCopy) > top($0) },"Global shortcuts sit above the Editor shortcuts")
        try check(rows.allSatisfy { top(restore) < top($0) },"Restore defaults follows the shortcut rows")
        let arrow = try recorder(.arrow),copy = try recorder(.copy),blur = try recorder(.blur)
        try check(arrow.title == "A" && text(arrow.superview!).contains("also 1"),"arrow shows its primary key and its second default")
        try check(copy.title == "C" && text(copy.superview!).contains("also ⌘C"),"copy shows C and ⌘C")

        record(arrow,try key("b"))
        let arrowNotice = try notice(.arrow)
        try check(!arrowNotice.isHidden && text(arrowNotice).contains("Blur"),"a clash names the action that uses the key")
        try check(button("Swap",in:arrowNotice) != nil && button("Cancel",in:arrowNotice) != nil,"a clash offers Swap and Cancel")
        try check(preferences.editorShortcuts == EditorShortcutMap() && !arrow.recording,"a clash changes nothing until confirmed")
        button("Cancel",in:arrowNotice)?.performClick(nil)
        try check(arrowNotice.isHidden && preferences.editorShortcuts == EditorShortcutMap() && arrow.title == "A","Cancel keeps the old binding")

        record(arrow,try key("b"))
        button("Swap",in:arrowNotice)?.performClick(nil);settle()
        let swapped = preferences.editorShortcuts
        try check(swapped.keys(for:.arrow) == [EditorKey("b"),EditorKey("1")] && swapped.keys(for:.blur) == [EditorKey("a")],"Swap trades the primary keys of both actions")
        try check(arrowNotice.isHidden && arrow.title == "B" && blur.title == "A","rows show the swapped keys")
        try check(AppSettings(defaults:defaults).editorShortcuts == swapped,"a swap persists across relaunch")
        try check(arrowTip() == "Arrow (B)","an open Editor tooltip shows the remapped key")
        try check(editor.makeMoreToolsMenu().items.first{$0.representedObject as? String == "blur"}?.title == "Blur (A)","the More tools menu shows the remapped key")
        editor.setTool(.select);let bKey = try key("b")
        try check(editorWindow.onKey?(bKey) == true && editor.canvas.tool == .arrow,"an open Editor follows the remap at once")

        record(try recorder(.pen),try key("z",.command,code:6))
        let penNotice = try notice(.pen)
        try check(!penNotice.isHidden && text(penNotice).contains("fixed") && text(penNotice).contains("Undo"),"a fixed macOS key is refused with a reason")
        try check(button("Swap",in:penNotice) == nil && preferences.editorShortcuts == swapped,"a fixed key offers no swap and changes nothing")
        record(try recorder(.save),try key("p"))
        try check(penNotice.isHidden && preferences.editorShortcuts.keys(for:.save) == [EditorKey("p"),EditorKey("s",modifiers:.command)],"a free key becomes the primary key directly")

        record(capture,try key("j",[.command,.control,.option,.shift],code:UInt16(kVK_ANSI_J)))
        try check(preferences.captureShortcut.key == "J" && capture.title == preferences.captureShortcut.display,"the Global recorder still records")
        restore.performClick(nil);settle()
        try check(preferences.captureShortcut == .capture && preferences.quickCopyShortcut == .quickCopy,"Restore defaults resets Global shortcuts")
        try check(preferences.editorShortcuts == EditorShortcutMap() && defaults.object(forKey:"editorShortcuts") == nil,"Restore defaults resets Editor shortcuts")
        let save = try recorder(.save)
        try check(capture.title == AppShortcut.capture.display && arrow.title == "A" && blur.title == "B" && save.title == "S","rows show the defaults again")
        try check(arrowTip() == "Arrow (A)","the Editor tooltip returns to the default key")
        return count
    }
}
