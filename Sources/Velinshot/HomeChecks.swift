import AppKit
import VelinshotCore

/// Home: its actions, the Recent screenshots grid and its empty and history-off states, live updates,
/// right-click actions, true-size reopen, thumbnails released on close, the launch setting and the white surface.
enum HomeChecks {
    static func run(directory:URL) throws -> Int {
        var count = 0
        func check(_ condition:@autoclosure ()->Bool,_ message:String) throws {
            guard condition() else { throw VelinshotError.invalidImage("Home check failed: \(message)") };count += 1
        }
        func isolated(_ name:String) throws -> (UserDefaults,String) {
            let domain = "com.jacknelson.velinshot.home.\(name)."+UUID().uuidString
            guard let defaults = UserDefaults(suiteName:domain) else { throw VelinshotError.invalidImage("Cannot create isolated Home preferences") }
            return (defaults,domain)
        }
        func settle(until condition:()->Bool) {
            let end = Date().addingTimeInterval(5)
            while !condition(),Date()<end { _ = RunLoop.main.run(mode:.default,before:Date().addingTimeInterval(0.01)) }
        }

        // The welcome setting becomes Show Home at launch, keeping a stored choice once.
        let (legacy,legacyDomain) = try isolated("legacy")
        defer { legacy.removePersistentDomain(forName:legacyDomain) }
        legacy.set(false,forKey:"showWelcome")
        let migrated = AppSettings(defaults:legacy)
        try check(!migrated.showHomeAtLaunch && legacy.object(forKey:"showWelcome") == nil,"a stored welcome choice carries over to Show Home at launch")
        migrated.showHomeAtLaunch = true
        try check(AppSettings(defaults:legacy).showHomeAtLaunch,"the move runs once, so a later choice sticks")
        let (defaults,domain) = try isolated("main")
        defer { defaults.removePersistentDomain(forName:domain) }
        let preferences = AppSettings(defaults:defaults)
        try check(preferences.showHomeAtLaunch,"Home opens at launch by default")
        try check(AppDelegate.showsHomeAtLaunch(preferences:preferences,demo:false,openingFiles:false),"launch shows Home")
        try check(!AppDelegate.showsHomeAtLaunch(preferences:preferences,demo:false,openingFiles:true) && !AppDelegate.showsHomeAtLaunch(preferences:preferences,demo:true,openingFiles:false),"opening files or the demo skips Home")
        preferences.showHomeAtLaunch = false
        try check(!AppDelegate.showsHomeAtLaunch(preferences:preferences,demo:false,openingFiles:false),"turning the setting off launches into the menu bar")
        preferences.showHomeAtLaunch = true

        // Surfaces: white in light, unchanged in dark.
        func resolved(_ name:NSAppearance.Name) -> NSColor? {
            var color:NSColor?
            NSAppearance(named:name)?.performAsCurrentDrawingAppearance { color = StudioPalette.surface.usingColorSpace(.sRGB) }
            return color
        }
        func near(_ color:NSColor?,_ r:CGFloat,_ g:CGFloat,_ b:CGFloat) -> Bool {
            guard let color else { return false }
            return abs(color.redComponent-r) < 0.002 && abs(color.greenComponent-g) < 0.002 && abs(color.blueComponent-b) < 0.002 && color.alphaComponent == 1
        }
        try check(near(resolved(.aqua),1,1,1),"the studio surface is white in light mode")
        try check(near(resolved(.darkAqua),0.115,0.119,0.145),"the studio surface keeps its dark value in dark mode")

        // Menus and Dock: Open Velinshot in the menu bar, Home in File, Dock click opens Home.
        let delegate = AppDelegate(preferences:preferences);delegate.presentsWindows = false
        let status = delegate.makeStatusMenu()
        try check(status.items.first?.title == "Open Velinshot" && status.items.first?.action == #selector(AppDelegate.showHome) && status.items.first?.target === delegate,"the menu-bar menu starts with Open Velinshot")
        let main = delegate.makeMainMenu()
        let file = main.items.first{$0.title == "File"}?.submenu
        try check(file?.items.contains{$0.title == "Home" && $0.action == #selector(AppDelegate.showHome)} == true,"File offers Home")
        try check(!(main.items+status.items).flatMap{[$0]+($0.submenu?.items ?? [])}.contains{$0.title.contains("History")},"no menu still offers the History window")
        try check(delegate.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false) && delegate.home?.isOpen == true,"clicking the Dock icon opens Home")
        delegate.home?.close()

        // Home with history off: actions and a one-line hint.
        let history = directory.appendingPathComponent("Home history",isDirectory:true)
        try? FileManager.default.removeItem(at:history)
        preferences.historyDirectory = history;preferences.historyEnabled = false
        let home = HomeController(preferences:preferences)
        let board = NSPasteboard.withUniqueName();home.pasteboard = board
        defer { home.close();board.releaseGlobally() }
        guard let window = home.window,let root = window.contentView else { throw VelinshotError.invalidImage("Home did not create a window") }
        window.appearance = NSAppearance(named:.aqua);window.setContentSize(NSSize(width:880,height:620))
        var actions:[String] = []
        home.onCapture = { actions.append("capture") };home.onOpen = { actions.append("open") };home.onPaste = { actions.append("paste") };home.onSettings = { actions.append("settings") }
        home.open();root.layoutSubtreeIfNeeded()
        try check(home.content == .historyOff && !home.hint.isHidden && home.hint.stringValue.contains("Settings") && home.collection.numberOfItems(inSection:0) == 0,"history off shows a one-line hint pointing at Settings")
        try check(home.hint.maximumNumberOfLines <= 1 && home.emptyState.isHidden,"the history-off hint is one line, without the empty state")
        for button in [home.captureButton,home.openButton,home.pasteButton,home.settingsButton] { button.performClick(nil) }
        try check(actions == ["capture","open","paste","settings"],"Capture, Open, Paste and Settings reach their actions")
        try check(home.captureButton.shortcut == preferences.captureShortcut.display,"Capture shows the current capture shortcut")
        try check(home.warning.isHidden,"no shortcut warning while the capture shortcut is registered")
        home.captureError = { "occupied" };home.refreshShortcut()
        try check(!home.warning.isHidden && home.warning.title.contains(preferences.captureShortcut.display),"a capture shortcut that failed to register shows a visible warning")
        home.warning.performClick(nil)
        try check(actions.last == "settings","the warning opens Settings")
        home.captureError = { nil };preferences.captureShortcut = .fallback
        try check(home.captureButton.shortcut == AppShortcut.fallback.display && home.warning.isHidden,"a new capture shortcut updates Capture at once")

        // History on, nothing saved: a friendly empty state.
        preferences.historyEnabled = true;root.layoutSubtreeIfNeeded()
        try check(home.content == .empty && !home.emptyState.isHidden && home.hint.isHidden,"history on but empty shows the empty state")
        let emptyText = home.emptyState.arrangedSubviews.compactMap{($0 as? NSTextField)?.stringValue}.joined(separator:" ")
        try check(emptyText.contains("No screenshots yet") && emptyText.contains(AppShortcut.fallback.display),"the empty state says how to capture with the current shortcut")

        // A grid of Recent screenshots, newest first, updating live.
        let source = try DemoFixture.make()
        let store = HistoryStore(directory:history)
        let wideState = DemoFixture.style()
        let wide = try store.save(image:source,state:wideState,scale:2)
        let crop = source.cropping(to:CGRect(x:0,y:0,width:source.width/2,height:source.height)) ?? source
        let tall = try store.save(image:crop,state:EditState())
        NotificationCenter.default.post(name:HomeController.historyChanged,object:nil)
        try check(home.content == .grid && home.entries.map(\.id) == [tall.id,wide.id],"saved captures fill the grid newest first")
        let editor = EditorController(source:source,state:DemoFixture.style(),sourceScale:2,preferences:preferences,supportDirectory:directory.appendingPathComponent("Home editor"))
        defer { editor.close() }
        try check(editor.persistHistory() && home.entries.first?.id == editor.historyEntry?.id && home.entries.count == 3,"a new capture appears in an open Home at once")
        root.layoutSubtreeIfNeeded();home.collection.layoutSubtreeIfNeeded()
        settle { home.loadedThumbnailCount == 3 }
        try check(home.collection.numberOfItems(inSection:0) == 3 && home.loadedThumbnailCount == 3,"visible cards load their thumbnails")
        let narrow = home.cardSize
        window.setContentSize(NSSize(width:1320,height:760));root.layoutSubtreeIfNeeded()
        func columns(_ size:NSSize,_ width:CGFloat) -> Int { Int((width-24+20)/(size.width+20)) }
        try check(columns(home.cardSize,1320-48) > columns(narrow,880-48) && home.cardSize.width >= 210 && narrow.width >= 210,"the grid reflows to more columns as Home widens")
        window.setContentSize(NSSize(width:880,height:620));root.layoutSubtreeIfNeeded()

        // Right-click: Copy, Show in Finder, Delete.
        guard let wideIndex = home.entries.firstIndex(where:{$0.id == wide.id}),let menu = home.contextMenu(for:wideIndex) else { throw VelinshotError.invalidImage("Missing Recent screenshot menu") }
        try check(menu.items.filter{!$0.isSeparatorItem}.map(\.title) == ["Copy","Show in Finder","Delete"] && menu.items.filter{!$0.isSeparatorItem}.allSatisfy{$0.target === home && $0.action != nil},"right-click offers Copy, Show in Finder and Delete")
        board.clearContents()
        if let copy = menu.items.first(where:{$0.title == "Copy"}) { home.copyEntry(copy) }
        settle { NSImage(pasteboard:board) != nil }
        let canvas = try CanvasRenderer.layout(sourceSize:CGSize(width:source.width,height:source.height),state:wideState).canvasSize
        try check(NSImage(pasteboard:board)?.size == CGSize(width:canvas.width/2,height:canvas.height/2),"Copy puts the finished Retina screenshot on the clipboard at its true size")

        // Click opens in the Editor with edits and scale; a copy after reopen keeps true size.
        var reopened:(CGImage,EditState,HistoryEntry)?
        home.onOpenEntry = { reopened = ($0,$1,$2) }
        home.openEntry(at:wideIndex)
        settle { reopened != nil }
        guard let (image,state,entry) = reopened else { throw VelinshotError.invalidImage("A Recent screenshot did not open") }
        try check(entry.id == wide.id && state == wideState && image.width == source.width,"clicking a Recent screenshot opens it with its edits")
        let reopenedEditor = EditorController(source:image,state:state,sourceScale:entry.pointScale,preferences:preferences,supportDirectory:directory.appendingPathComponent("Home reopen"))
        defer { reopenedEditor.close() }
        reopenedEditor.historyEntry = entry;reopenedEditor.pasteboard = board;reopenedEditor.copyImage(original:true)
        try check(entry.pointScale == 2 && NSImage(pasteboard:board)?.size == CGSize(width:CGFloat(image.width)/2,height:CGFloat(image.height)/2),"a Retina screenshot reopened from Recent screenshots pastes at pixels divided by its scale")

        guard let tallIndex = home.entries.firstIndex(where:{$0.id == tall.id}),let delete = home.contextMenu(for:tallIndex)?.items.first(where:{$0.title == "Delete"}) else { throw VelinshotError.invalidImage("Missing Delete") }
        home.deleteEntry(delete)
        try check(home.entries.count == 2 && !home.entries.contains{$0.id == tall.id} && !FileManager.default.fileExists(atPath:history.appendingPathComponent(tall.imageFile).path),"Delete removes the screenshot from the grid and the disk")

        // Closing Home releases every thumbnail.
        root.layoutSubtreeIfNeeded();home.collection.layoutSubtreeIfNeeded()
        settle { home.loadedThumbnailCount == 2 }
        weak var probe = (home.collection.visibleItems().compactMap{$0 as? RecentScreenshotItem}.first{$0.thumbnail != nil})?.thumbnail
        try check(probe != nil,"a visible card holds its thumbnail while Home is open")
        autoreleasepool { home.close() }
        settle { probe == nil }
        try check(!home.isOpen && home.loadedThumbnailCount == 0 && home.collection.numberOfItems(inSection:0) == 0 && home.entries.isEmpty,"closing Home drops its cards and entries")
        try check(probe == nil,"closing Home releases the decoded thumbnails")
        NotificationCenter.default.post(name:HomeController.historyChanged,object:nil)
        try check(home.entries.isEmpty,"a closed Home ignores history changes")

        // Keep history and Clear history live in Settings.
        let shortcuts = GlobalShortcuts(preferences:preferences)
        let settings = SettingsController(shortcuts:shortcuts,preferences:preferences)
        defer { settings.close();shortcuts.suspend() }
        guard let settingsRoot = settings.window?.contentView else { throw VelinshotError.invalidImage("Settings did not create a window") }
        func all(_ view:NSView)->[NSView] { [view]+view.subviews.flatMap(all) }
        func identified(_ value:String)->NSButton? { all(settingsRoot).first{$0.identifier?.rawValue == value} as? NSButton }
        guard let keep = identified("settings.keep-history"),let clear = identified("settings.clear-history"),let showHome = identified("settings.show-home") else { throw VelinshotError.invalidImage("Settings is missing a history or Home control") }
        try check(keep.title == "Keep history" && keep.state == .on && clear.title == "Clear history…" && showHome.title == "Show Home at launch","Keep history, Clear history and Show Home at launch are in Settings")
        showHome.performClick(nil)
        try check(!preferences.showHomeAtLaunch,"Show Home at launch is saved from Settings")
        home.open()
        try settings.clearHistory()
        let remaining = try store.entries()
        try check(home.content == .empty && remaining.isEmpty,"Clear history empties Recent screenshots in an open Home")
        keep.performClick(nil)
        try check(!preferences.historyEnabled && home.content == .historyOff,"Keep history off returns Home to its hint")
        home.close()
        return count
    }
}
