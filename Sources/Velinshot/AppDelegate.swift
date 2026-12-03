import AppKit
import UniformTypeIdentifiers
import VelinshotCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let capture = CaptureController()
    private let shortcuts = GlobalShortcuts()
    private(set) var editors:[EditorController] = []
    private var statusItem:NSStatusItem?
    private let preferences:AppSettings
    /// Home is built on first use and kept; it drops its thumbnails whenever it closes.
    private(set) var home:HomeController?
    /// Checks turn this off so Home opens without ordering a window on screen or activating the app.
    var presentsWindows = true
    private lazy var updater = UpdaterController { [weak self] in
        guard let self else { return UpdateWorkState(modal:true) }
        return UpdateWorkState(capturing:self.capture.isCapturing,preparingImage:self.importer.isBusy,openEditors:self.editors.count,modal:NSApp.modalWindow != nil)
    }
    private lazy var settings:SettingsController = {
        let controller = SettingsController(shortcuts:shortcuts,updater:updater)
        controller.onRefresh = { [weak self] in self?.home?.refreshShortcut() }
        return controller
    }()
    private var settingsObserver:NSObjectProtocol?
    private var closeObserver:NSObjectProtocol?
    private var pendingURLs:[URL] = []
    private let importer = LatestImageWork<PreparedDocument>()
    private var loadingTask:DispatchWorkItem?
    private var loadingWindow:LoadingController?
    /// The last closed screenshot lives on disk, never in memory, so closing the last Editor frees its pixels.
    private let closedStore:ClosedScreenshotStore
    private let closedQueue = DispatchQueue(label:"app.velinshot.closed-screenshot",qos:.utility)
    private(set) var canReopenClosed = false
    private let supportDirectory:URL
    private var lastHistoryDirectory = AppSettings.shared.historyDirectory
    private var activeEditor:EditorController? { editors.first(where:{$0.window?.isKeyWindow == true}) ?? editors.last }

    init(preferences:AppSettings = .shared,supportDirectory:URL = AppSettings.supportDirectory) {
        self.preferences = preferences;self.supportDirectory = supportDirectory
        // The per-user temporary folder, not Application Support, so nothing lingers when history is off.
        let closedDirectory = supportDirectory == AppSettings.supportDirectory
            ? FileManager.default.temporaryDirectory.appendingPathComponent("Velinshot",isDirectory:true) : supportDirectory
        closedStore = ClosedScreenshotStore(fileURL:closedDirectory.appendingPathComponent("Last closed screenshot.velinshot"))
        super.init()
    }
    /// Home opens at launch unless the setting is off, files were opened with the app, or the demo runs.
    static func showsHomeAtLaunch(preferences:AppSettings,demo:Bool,openingFiles:Bool) -> Bool { !demo && !openingFiles && preferences.showHomeAtLaunch }
    func applicationDidFinishLaunching(_ notification:Notification) {
        NSApp.appearance = nil
        lastAppIcon = AppSettings.shared.appIcon;lastAppIcon.apply()
        closedQueue.async { [closedStore] in closedStore.clear() }
        buildMenus()
        updater.start()
        shortcuts.onCapture = { [weak self] in self?.takeCapture() }
        shortcuts.onQuickCopy = { [weak self] in self?.takeCapture(quickCopy:true) }
        shortcuts.refresh()
        settingsObserver = NotificationCenter.default.addObserver(forName:AppSettings.changed,object:nil,queue:.main) { [weak self] _ in self?.settingsDidChange() }
        closeObserver = NotificationCenter.default.addObserver(forName:NSWindow.willCloseNotification,object:nil,queue:.main) { [weak self] _ in DispatchQueue.main.async { self?.updateDockPolicy();self?.updater.workStateDidChange() } }
        if CommandLine.arguments.contains("--demo") {
            do { present(try DemoFixture.make(),state:DemoFixture.style(),title:"Studio notes · Demo") } catch { showError(error) }
        } else if !pendingURLs.isEmpty { openURLs(pendingURLs);pendingURLs.removeAll() }
        else if Self.showsHomeAtLaunch(preferences:preferences,demo:false,openingFiles:false) { showHome() }
        else { NSApp.setActivationPolicy(.accessory) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        updater.mayTerminateForUpdate() ? .terminateNow : .terminateCancel
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        if !flag { showHome() }
        return true
    }
    func application(_ application:NSApplication,open urls:[URL]) {
        if statusItem == nil { pendingURLs.append(contentsOf:urls) } else { openURLs(urls) }
    }
    func applicationWillTerminate(_ notification:Notification) {
        importer.cancel();finishLoading()
        editors.forEach{$0.persistHistory()}
        // Reopen Closed Screenshot lasts for one session, as it did when the screenshot was kept in memory.
        closedQueue.sync { closedStore.clear() }
        if let settingsObserver { NotificationCenter.default.removeObserver(settingsObserver) }
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
    }
    private func buildMenus() {
        NSApp.mainMenu = makeMainMenu()
        if let window = NSApp.mainMenu?.items.first(where:{$0.title == "Window"})?.submenu { NSApp.windowsMenu = window }
        if let help = NSApp.mainMenu?.items.first(where:{$0.title == "Help"})?.submenu { NSApp.helpMenu = help }
        statusItem = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        statusItem?.button?.image = Brand.symbol("viewfinder",size:17);statusItem?.button?.image?.isTemplate = true;statusItem?.button?.toolTip = "Velinshot · Beautiful screenshots, native speed"
        statusItem?.menu = makeStatusMenu()
    }
    func makeMainMenu() -> NSMenu {
        let bar = NSMenu()
        let app = NSMenu();let appItem = NSMenuItem();appItem.submenu = app;bar.addItem(appItem)
        add("About Velinshot",to:app,action:#selector(about));app.addItem(.separator())
        add("Settings…",to:app,key:",",action:#selector(showSettings));add("Check for Updates…",to:app,action:#selector(checkUpdates));app.addItem(.separator())
        add("Hide Velinshot",to:app,key:"h",action:#selector(NSApplication.hide(_:)),target:NSApp)
        add("Quit Velinshot",to:app,key:"q",action:#selector(NSApplication.terminate(_:)),target:NSApp)
        let file = NSMenu(title:"File");let fileItem = NSMenuItem(title:"File",action:nil,keyEquivalent:"");fileItem.submenu = file;bar.addItem(fileItem)
        add("New Capture",to:file,action:#selector(newCapture));add("Capture Display",to:file,action:#selector(captureDisplay));add("Capture and Copy",to:file,action:#selector(quickCapture));file.addItem(.separator())
        add("Open Image…",to:file,key:"o",action:#selector(openImage));let paste = add("Open from Clipboard",to:file,key:"v",action:#selector(openClipboard));paste.keyEquivalentModifierMask = [.command,.shift]
        let home = add("Home",to:file,key:"h",action:#selector(showHome));home.keyEquivalentModifierMask = [.command,.shift];let reopen = add("Reopen Closed Screenshot",to:file,key:"t",action:#selector(reopenClosed));reopen.keyEquivalentModifierMask = [.command,.shift];file.addItem(.separator())
        add("Save…",to:file,key:"s",action:#selector(save));add("Save Original…",to:file,action:#selector(saveOriginal));add("Copy Original",to:file,action:#selector(copyOriginal));add("Share Screenshot…",to:file,action:#selector(share));file.addItem(.separator());add("Close",to:file,key:"w",action:#selector(NSWindow.performClose(_:)),target:nil)
        let edit = NSMenu(title:"Edit");let editItem = NSMenuItem(title:"Edit",action:nil,keyEquivalent:"");editItem.submenu = edit;bar.addItem(editItem)
        add("Undo",to:edit,key:"z",action:#selector(undo(_:)),target:nil)
        let redo = add("Redo",to:edit,key:"z",action:#selector(redo(_:)),target:nil);redo.keyEquivalentModifierMask = [.command,.shift]
        edit.addItem(.separator());add("Cut",to:edit,key:"x",action:#selector(NSText.cut(_:)),target:nil);add("Copy",to:edit,key:"c",action:#selector(NSText.copy(_:)),target:nil);add("Paste",to:edit,key:"v",action:#selector(NSText.paste(_:)),target:nil);add("Select All",to:edit,key:"a",action:#selector(NSText.selectAll(_:)),target:nil)
        edit.addItem(.separator());add("Select and Copy Image Text…",to:edit,action:#selector(recognizeText))
        let window = NSMenu(title:"Window");let windowItem = NSMenuItem(title:"Window",action:nil,keyEquivalent:"");windowItem.submenu = window;bar.addItem(windowItem)
        add("Minimize",to:window,key:"m",action:#selector(NSWindow.performMiniaturize(_:)),target:nil);add("Bring All to Front",to:window,action:#selector(NSApplication.arrangeInFront(_:)),target:NSApp)
        let help = NSMenu(title:"Help");let helpItem = NSMenuItem(title:"Help",action:nil,keyEquivalent:"");helpItem.submenu = help;bar.addItem(helpItem)
        add("Keyboard Shortcuts",to:help,action:#selector(shortcutHelp));add("Open Demo Image",to:help,action:#selector(openDemo))
        return bar
    }
    func makeStatusMenu() -> NSMenu {
        let status = NSMenu()
        add("Open Velinshot",to:status,action:#selector(showHome));status.addItem(.separator())
        add("Capture and Edit",to:status,action:#selector(newCapture));add("Capture Display",to:status,action:#selector(captureDisplay));add("Capture and Copy",to:status,action:#selector(quickCapture));status.addItem(.separator())
        add("Open Image…",to:status,action:#selector(openImage));add("Open from Clipboard",to:status,action:#selector(openClipboard));add("Reopen Closed Screenshot",to:status,action:#selector(reopenClosed));status.addItem(.separator());add("Settings…",to:status,action:#selector(showSettings));add("Quit Velinshot",to:status,action:#selector(NSApplication.terminate(_:)),target:NSApp)
        return status
    }
    @discardableResult private func add(_ title:String,to menu:NSMenu,key:String = "",action:Selector,target:AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title:title,action:action,keyEquivalent:key)
        if target == nil,[#selector(NSText.cut(_:)),#selector(NSText.copy(_:)),#selector(NSText.paste(_:)),#selector(NSText.selectAll(_:)),#selector(undo(_:)),#selector(redo(_:)),#selector(NSWindow.performClose(_:)),#selector(NSWindow.performMiniaturize(_:))].contains(action) { item.target = nil }
        else { item.target = target ?? self }
        menu.addItem(item);return item
    }
    @objc func showHome() {
        let controller = home ?? makeHome()
        if presentsWindows { controller.showWindow(nil) } else { controller.open() }
    }
    private func makeHome() -> HomeController {
        let controller = HomeController(preferences:preferences)
        controller.captureError = { [weak self] in self?.shortcuts.captureError }
        controller.onCapture = { [weak self] in self?.takeCapture() }
        controller.onOpen = { [weak self] in self?.openImage() }
        controller.onPaste = { [weak self] in self?.openClipboard() }
        controller.onSettings = { [weak self] in self?.showSettings() }
        controller.onOpenEntry = { [weak self] image,state,entry in self?.present(image,state:state,historyEntry:entry,scale:entry.pointScale) }
        home = controller;return controller
    }
    private func takeCapture(quickCopy:Bool = false,display:Bool = false) {
        if NSApp.modalWindow == nil,!capture.isCapturing { importer.cancel();finishLoading() }
        capture.begin(display ? .display : .area) { [weak self] result in
            defer { self?.updater.workStateDidChange() }
            switch result {
            case .success(let image):
                self?.prepareImages([(.image(image,scale:self?.capture.scale ?? 1),nil,"Screenshot")],quickCopy:quickCopy)
            case .failure(let error):
                if let failure = error as? CaptureFailure,case .cancelled = failure { return }
                self?.showCaptureError(error)
            }
        }
        updater.workStateDidChange()
    }
    func present(_ image:CGImage,state:EditState? = nil,title:String = "Screenshot",historyEntry:HistoryEntry? = nil,preparedPreview:ImagePreview? = nil,preparedAnalysis:DocumentAnalysis = DocumentAnalysis(),scale:CGFloat = 1) {
        guard let preparedPreview else { prepareImages([(.image(image,scale:scale),state,title)],historyEntry:historyEntry);return }

        let editor = EditorController(source:image,state:state,title:title,preparedPreview:preparedPreview,preparedAnalysis:preparedAnalysis,sourceScale:scale,preferences:preferences,supportDirectory:supportDirectory)
        editor.historyEntry = historyEntry
        editor.onClose = { [weak self,weak editor] in
            if let editor { self?.rememberClosed(editor.source,state:editor.state,title:editor.window?.title ?? "Screenshot",historyEntry:editor.historyEntry,scale:editor.sourceScale) }
            self?.editors.removeAll{$0 === editor}
            self?.updater.workStateDidChange()
            DispatchQueue.main.async { [weak self] in self?.updateDockPolicy() }
        }
        editor.onCapture = { [weak self] in self?.takeCapture() }
        editor.onOpen = { [weak self] in self?.openImage() }
        editor.onPaste = { [weak self] in self?.openClipboard() }
        editor.onSettings = { [weak self] in self?.showSettings() }
        editor.onHome = { [weak self] in self?.showHome() }
        editor.onImportURL = { [weak self] in self?.openURL($0) }
        editor.onImportData = { [weak self] data in self?.prepareImages([(.encoded(data),nil,"Screenshot")]) }
        editors.append(editor);if presentsWindows { editor.showWindow(nil) };editor.persistHistory();updater.workStateDidChange()
    }
    /// Writes the screenshot off the main thread; the image is released as soon as the file is written.
    private func rememberClosed(_ image:CGImage,state:EditState,title:String,historyEntry:HistoryEntry?,scale:CGFloat) {
        let closed = ClosedScreenshot(state:state,title:title,scale:Double(scale),historyEntry:historyEntry,historyDirectory:preferences.historyDirectory)
        canReopenClosed = true
        var pending:CGImage? = image
        closedQueue.async { [weak self,closedStore] in
            if let image = pending { try? closedStore.save(image:image,screenshot:closed) }
            pending = nil
            DispatchQueue.main.async { self?.relieveMemoryIfIdle() }
        }
    }
    private func updateDockPolicy() {
        guard !NSApp.windows.contains(where:{$0.isVisible}) else { return }
        if AppSettings.shared.hideDockWhenClosed { NSApp.setActivationPolicy(.accessory) }
        // Once the last window has gone and its pixels are freed, hand the emptied malloc pages back to macOS.
        // One deferred call per close, never a timer, so an idle menu bar app does no work.
        DispatchQueue.main.asyncAfter(deadline:.now()+1) { [weak self] in self?.relieveMemoryIfIdle() }
    }
    private func relieveMemoryIfIdle() {
        guard editors.isEmpty,!importer.isBusy,!NSApp.windows.contains(where:{$0.isVisible}) else { return }
        malloc_zone_pressure_relief(nil,0)
    }
    private var lastAppIcon = AppIconChoice.default
    private func settingsDidChange() {
        let directory = AppSettings.shared.historyDirectory
        if directory != lastHistoryDirectory {
            editors.forEach{$0.historyEntry = nil}
            lastHistoryDirectory = directory
        }
        let icon = AppSettings.shared.appIcon
        if icon != lastAppIcon { lastAppIcon = icon;icon.apply() }
        shortcuts.refresh();settings.refresh();home?.refreshShortcut()
    }
    static func backgroundImage(for id:String?) -> CGImage? {
        guard let id,UUID(uuidString:id) != nil else { return nil }
        return try? ImageLoader.load(url:AppSettings.supportDirectory.appendingPathComponent("Backgrounds",isDirectory:true).appendingPathComponent(id+".png"))
    }
    private func openURL(_ url:URL) { openURLs([url]) }
    private func openURLs(_ urls:[URL]) { prepareImages(urls.map{(.file($0),nil,$0.lastPathComponent)}) }
    private func prepareImages(_ requests:[(ImageInput,EditState?,String)],historyEntry:HistoryEntry? = nil,quickCopy:Bool = false) {
        guard !requests.isEmpty else { return }
        finishLoading()
        let style = AppSettings.shared.style,historyDirectory = AppSettings.shared.historyDirectory
        importer.submitBatch(requests.map { input,state,title in { ticket in
            try DocumentPreparation.prepare(input,style:style,state:state,title:title,quickCopy:quickCopy,ticket:ticket)
        } }) { [weak self] result in
            guard let self else { return }
            defer { self.updater.workStateDidChange() }
            if !self.importer.isBusy { self.finishLoading() }
            switch result {
            case .success(let prepared):
                if quickCopy { self.copyPrepared(prepared) }
                else {
                    let entry = historyDirectory == AppSettings.shared.historyDirectory ? historyEntry : nil
                    self.present(prepared.source,state:prepared.state,title:prepared.title,historyEntry:entry,preparedPreview:prepared.preview,preparedAnalysis:prepared.analysis,scale:prepared.scale)
                }
            case .failure(let error):self.showError(error)
            }
        }
        updater.workStateDidChange()
        // A one-shot delayed surface avoids flashing a window for small files.
        let task = DispatchWorkItem { [weak self] in
            guard let self,self.importer.isBusy else { return }
            let controller = LoadingController(title:requests.count == 1 ? requests[0].2 : "\(requests.count) images")
            controller.onCancel = { [weak self] in self?.importer.cancel();self?.finishLoading() }
            self.loadingWindow = controller;controller.showWindow(nil)
        }
        loadingTask = task;DispatchQueue.main.asyncAfter(deadline:.now()+0.12,execute:task)
    }
    private func finishLoading() { loadingTask?.cancel();loadingTask = nil;loadingWindow?.close();loadingWindow = nil;updater.workStateDidChange() }
    private func copyPrepared(_ prepared:PreparedDocument) {
        guard let output = prepared.quickCopyOutput else { return }
        let size = ClipboardImage.pointSize(of:output,source:prepared.source,state:prepared.state,scale:prepared.scale)
        guard ClipboardImage.write(output,pointSize:size,to:.general) else { showError(VelinshotError.invalidImage("Clipboard is busy. Try again."));return }
        var entry:HistoryEntry?,historyError:Error?
        if AppSettings.shared.historyEnabled {
            do { entry = try HistoryStore(directory:AppSettings.shared.historyDirectory).save(image:prepared.source,state:prepared.state,scale:prepared.scale);NotificationCenter.default.post(name:HomeController.historyChanged,object:nil) }
            catch { historyError = error }
        }
        rememberClosed(prepared.source,state:prepared.state,title:prepared.title,historyEntry:entry,scale:prepared.scale)
        if AppSettings.shared.sound { NSSound(named:"Pop")?.play() }
        if let historyError {
            let alert = NSAlert();alert.messageText = "Copied, but history was not saved";alert.informativeText = historyError.localizedDescription+" Choose another history folder in Settings. You can still reopen the screenshot from File → Reopen Closed Screenshot.";alert.runModal()
        }
    }
    @objc func newCapture() { takeCapture() }
    @objc func quickCapture() { takeCapture(quickCopy:true) }
    @objc func captureDisplay() { takeCapture(display:true) }
    @objc func openImage() {
        let panel = NSOpenPanel();panel.allowedContentTypes = [.image];panel.canChooseDirectories = false;panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { openURLs(panel.urls) }
    }
    @objc func openClipboard() {
        let board = NSPasteboard.general
        if let data = board.data(forType:.png) ?? board.data(forType:.tiff) { prepareImages([(.encoded(data),nil,"Screenshot")]);return }
        if let urls = board.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL],let url = urls.first { openURL(url);return }
        let alert = NSAlert();alert.messageText = "No image on the clipboard";alert.informativeText = "Copy an image first, or choose Open Image to edit a file.";alert.runModal()
    }
    @objc func showSettings() { settings.showWindow(nil) }
    @objc func save() { activeEditor?.saveImage() }
    @objc func saveOriginal() { activeEditor?.saveImage(original:true) }
    @objc func copyOriginal() { activeEditor?.copyImage(original:true) }
    @objc func share() { if let editor = activeEditor,let root = editor.window?.contentView { editor.shareScreenshot(root) } }
    @objc func recognizeText() { activeEditor?.recognizeText() }
    @objc func reopenClosed() {
        guard canReopenClosed else { return }
        closedQueue.async { [weak self,closedStore] in
            let result = Result { try closedStore.load() }
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let stored?):
                    let entry = stored.screenshot.historyDirectory?.standardizedFileURL == self.preferences.historyDirectory.standardizedFileURL ? stored.screenshot.historyEntry : nil
                    self.present(stored.image,state:stored.screenshot.state,title:stored.screenshot.title,historyEntry:entry,scale:stored.screenshot.pointScale)
                case .success(nil):self.canReopenClosed = false
                case .failure(let error):self.canReopenClosed = false;self.closedQueue.async { [closedStore = self.closedStore] in closedStore.clear() };self.showError(error)
                }
            }
        }
    }
    @objc func copy(_ sender:Any?) { activeEditor?.copyImage() }
    @objc func undo(_ sender:Any?) { activeEditor?.undoEdit() }
    @objc func redo(_ sender:Any?) { activeEditor?.redoEdit() }
    func validateMenuItem(_ menuItem:NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(checkUpdates):return updater.canCheckForUpdates
        case #selector(reopenClosed):return canReopenClosed
        case #selector(save),#selector(saveOriginal),#selector(copyOriginal),#selector(share),#selector(recognizeText):return activeEditor != nil
        case #selector(undo(_:)):return activeEditor?.canUndo ?? false
        case #selector(redo(_:)):return activeEditor?.canRedo ?? false
        case #selector(newCapture),#selector(captureDisplay),#selector(quickCapture):return !capture.isCapturing
        default:return true
        }
    }
    @objc func openDemo() { do { present(try DemoFixture.make(),state:DemoFixture.style(),title:"Studio notes · Demo") } catch { showError(error) } }
    @objc func about() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Development"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Development"
        NSApp.orderFrontStandardAboutPanel(options:[.applicationName:"Velinshot",.applicationVersion:version,.version:build,.credits:NSAttributedString(string:"Beautiful screenshots. Native speed. Free forever.\nBuilt with Swift and macOS. MIT licensed.\ngithub.com/Jacknelson6/Velinshot")])
    }
    @objc func shortcutHelp() {
        let alert = NSAlert();alert.messageText = "A shorter way to share."
        let map = AppSettings.shared.editorShortcuts
        func keys(_ action:EditorAction) -> String { map.keys(for:action).map(\.display).joined(separator:" or ") }
        func tools(_ list:[EditorTool]) -> String { list.map { "\($0.name) \(keys($0.action))" }.joined(separator:" · ") }
        alert.informativeText = "Capture: \(AppSettings.shared.captureShortcut.display)\nCapture selection: drag an area; Space for a window; Esc cancels\nCopy: \(keys(.copy))\nSave with destination picker: \(keys(.save))\nUndo / redo: ⌘Z / ⇧⌘Z\n\(tools([.pen,.arrow,.rectangle,.ellipse,.text]))\n\(tools([.highlighter,.blur,.redact,.number,.crop]))\n\(tools([.select,.line])) · Delete removes selected mark\nFit ⌘0 · Zoom ⌘+ / ⌘−\n\nChange Editor shortcuts in Settings. Letter shortcuts stay out of the way while typing text."
        alert.runModal()
    }
    @objc private func checkUpdates() {
        updater.checkForUpdates(nil)
    }
    private func showCaptureError(_ error:Error) {
        let alert = NSAlert();alert.messageText = "Capture needs your attention";alert.informativeText = error.localizedDescription
        if let failure = error as? CaptureFailure,case .permission = failure {
            alert.addButton(withTitle:"Open macOS Settings");alert.addButton(withTitle:"Show This App");alert.addButton(withTitle:"Later")
            NSApp.activate(ignoringOtherApps:true)
            switch alert.runModal() {
            case .alertFirstButtonReturn:
                if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
            case .alertSecondButtonReturn: NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            default: break
            }
            return
        }
        alert.addButton(withTitle:"Open Settings");alert.addButton(withTitle:"Later")
        NSApp.activate(ignoringOtherApps:true)
        if alert.runModal() == .alertFirstButtonReturn { showSettings() }
    }
    private func showError(_ error:Error) { NSApp.activate(ignoringOtherApps:true);NSAlert(error:error).runModal() }
}
