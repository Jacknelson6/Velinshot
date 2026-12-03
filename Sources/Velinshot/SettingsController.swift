import AppKit
import ServiceManagement
import VelinshotCore

final class SettingsController: NSWindowController,NSTextFieldDelegate {
    private let shortcuts: GlobalShortcuts
    private let updater: UpdaterController?
    private let preferences: AppSettings
    private var updateObserver:NSObjectProtocol?
    private var updateCheck:NSButton?
    private var updateNow:NSButton?
    private var updateNote:NSTextField?
    private var errorLabel = SettingsController.note("",lines:4)
    private var permissionLabel = SettingsController.note("",lines:3)
    /// One column for every shortcut recorder, wide enough for ⌃⌥⌘5 and the recording prompt.
    static let recorderWidth:CGFloat = 170
    private var captureRecorder: ShortcutRecorder!
    private var copyRecorder: ShortcutRecorder!
    private var editorRows:[EditorAction:(recorder:KeyRecorder,also:NSTextField,notice:NSStackView,message:NSTextField,swap:NSButton,cancel:NSButton)] = [:]
    /// A key chosen for an action that another action already uses, waiting for Swap or Cancel.
    private(set) var pendingSwap:(key:EditorKey,action:EditorAction)?
    private var loginButton: NSButton!
    private var iconTiles:[AppIconTile] = []
    var onClose: (() -> Void)?
    var onRefresh: (() -> Void)?
    init(shortcuts:GlobalShortcuts,updater:UpdaterController? = nil,preferences:AppSettings = .shared) {
        self.shortcuts = shortcuts;self.updater = updater;self.preferences = preferences
        let window = NSWindow(contentRect:CGRect(x:0,y:0,width:520,height:660),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        window.title = "Velinshot Settings";window.isReleasedWhenClosed = false
        super.init(window:window)
        build()
        if let updater {
            updateObserver = NotificationCenter.default.addObserver(forName:UpdaterController.stateChanged,object:updater,queue:.main) { [weak self] _ in self?.refreshUpdates() }
        }
        window.center()
    }
    deinit { if let updateObserver { NotificationCenter.default.removeObserver(updateObserver) } }
    required init?(coder:NSCoder) { fatalError("init(coder:) is unavailable") }
    override func showWindow(_ sender:Any?) {
        refresh();NSApp.setActivationPolicy(.regular);super.showWindow(sender);window?.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
    }
    func refresh() {
        errorLabel.stringValue = [shortcuts.captureError,shortcuts.quickCopyError].compactMap{$0}.joined(separator:"\n")
        errorLabel.isHidden = errorLabel.stringValue.isEmpty
        captureRecorder?.shortcut = preferences.captureShortcut;copyRecorder?.shortcut = preferences.quickCopyShortcut
        refreshEditorRows()
        for tile in iconTiles { tile.selected = tile.choice == preferences.appIcon }
        permissionLabel.stringValue = CGPreflightScreenCaptureAccess() ? "Screen capture access is enabled." : "This app copy needs capture access. If the macOS switch is already on, remove its entry and add this copy again."
        loginButton?.state = SMAppService.mainApp.status == .enabled ? .on : .off
        refreshUpdates()
        onRefresh?()
    }
    private func build() {
        guard let root = window?.contentView else { return }
        let preferences = self.preferences
        let scroll = NSScrollView();scroll.hasVerticalScroller = true;scroll.autohidesScrollers = true;scroll.drawsBackground = false
        root.addSubview(scroll);scroll.pin(to:root)
        let document = FlippedView();document.translatesAutoresizingMaskIntoConstraints = false;scroll.documentView = document
        document.widthAnchor.constraint(equalTo:scroll.contentView.widthAnchor).isActive = true
        let stack = NSStackView();stack.orientation = .vertical;stack.alignment = .leading;stack.spacing = 12
        document.addSubview(stack);stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo:document.topAnchor,constant:24),stack.leadingAnchor.constraint(equalTo:document.leadingAnchor,constant:26),stack.trailingAnchor.constraint(equalTo:document.trailingAnchor,constant:-26),stack.bottomAnchor.constraint(equalTo:document.bottomAnchor,constant:-24)])
        func add(_ view:NSView,after spacing:CGFloat? = nil) {
            stack.addArrangedSubview(view);view.translatesAutoresizingMaskIntoConstraints = false;view.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive = true
            if let spacing { stack.setCustomSpacing(spacing,after:view) }
            if let label = view as? WrappingLabel { label.preferredMaxLayoutWidth = root.bounds.width-52 }
        }
        add(Brand.label("Make it feel like yours.",size:22,weight:.semibold))
        add(Brand.label("Fast capture, quiet defaults, everything on your Mac.",size:12))
        add(section("Shortcuts"))
        add(subheading("Global, in any app"),after:6)
        captureRecorder = ShortcutRecorder(shortcut:preferences.captureShortcut) { [weak self] value in self?.preferences.captureShortcut = value;self?.refresh() }
        copyRecorder = ShortcutRecorder(shortcut:preferences.quickCopyShortcut) { [weak self] value in self?.preferences.quickCopyShortcut = value;self?.refresh() }
        captureRecorder.identifier = .init("shortcut.global.capture");copyRecorder.identifier = .init("shortcut.global.quick-copy")
        add(card([shortcutRow("Capture and edit",recorder:captureRecorder),shortcutRow("Capture and copy",recorder:copyRecorder)],identifier:"shortcut.card.global"),after:10)
        errorLabel.textColor = .systemOrange;errorLabel.isHidden = true;add(errorLabel,after:10)
        let retry = ActionButton(title:"Retry shortcuts") { [weak self] in self?.shortcuts.refresh();self?.refresh() }
        let fallback = ActionButton(title:"Use ⌘⇧2 for capture") { [weak self] in self?.preferences.captureShortcut = .fallback;self?.refresh() }
        let restore = ActionButton(title:"Use ⌘4") { [weak self] in self?.preferences.captureShortcut = .capture;self?.refresh() }
        let globalActions = NSStackView(views:[retry,restore,fallback]);globalActions.identifier = .init("shortcut.global-actions");add(globalActions)
        add(subheading("Editor"),after:4)
        let editorNote = Self.note("Work while a screenshot is open. Standard macOS keys such as ⌘Z, Esc, Delete and Tab stay fixed.",lines:3)
        editorNote.identifier = .init("shortcut.editor-note");add(editorNote,after:10)
        let order:[EditorAction] = [.select,.arrow,.rectangle,.text,.highlighter,.redact,.crop,.pen,.line,.ellipse,.number,.blur,.copy,.save]
        add(card(order.map(editorRow),identifier:"shortcut.card.editor"),after:10)
        var recorders:[KeyRecorder] = [captureRecorder,copyRecorder];recorders += editorRows.values.map(\.recorder)
        for recorder in recorders {
            recorder.onRecordingChange = { [weak self] recording in
                if recording { self?.shortcuts.suspend() } else { self?.shortcuts.resume();self?.refresh() }
            }
        }
        let restoreAll = ActionButton(title:"Restore defaults") { [weak self] in self?.restoreDefaultShortcuts() }
        restoreAll.identifier = .init("shortcut.restore-defaults");restoreAll.setAccessibilityLabel("Restore default shortcuts")
        let restoreBar = NSStackView();restoreBar.addView(restoreAll,in:.trailing);add(restoreBar)
        refreshEditorRows()
        add(section("Screen capture"))
        add(permissionLabel)
        let permission = ActionButton(title:"Request capture access…") { [weak self] in
            _ = CGRequestScreenCaptureAccess()
            self?.refresh()
        }
        let openSettings = ActionButton(title:"Open Screen Recording settings") {
            if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
        }
        add(NSStackView(views:[permission,openSettings]))
        add(ActionButton(title:"Show This App in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) })
        add(section("App icon"))
        iconTiles = AppIconChoice.allCases.map { choice in
            AppIconTile(choice:choice) { [weak self] in self?.preferences.appIcon = choice;self?.refresh() }
        }
        for tile in iconTiles { tile.selected = tile.choice == preferences.appIcon }
        let tiles = NSStackView(views:iconTiles);tiles.spacing = 10;tiles.identifier = .init("settings.app-icon")
        tiles.setAccessibilityRole(.radioGroup);tiles.setAccessibilityLabel("App icon");add(tiles)
        add(Self.note("Shows in the Dock, the app switcher and Velinshot windows, and on the Dock icon while Velinshot is closed. Finder keeps the Dark icon.",lines:3))
        add(section("Workflow"))
        add(check("Close screenshot after copying",value:preferences.closeAfterCopy){preferences.closeAfterCopy = $0})
        add(check("Hide Velinshot windows while capturing",value:preferences.hideDuringCapture){preferences.hideDuringCapture = $0})
        add(check("Hide Dock icon when the last window closes",value:preferences.hideDockWhenClosed){preferences.hideDockWhenClosed = $0})
        add(check("Play a sound after copying or saving",value:preferences.sound){preferences.sound = $0})
        let showHome = check("Show Home at launch",value:preferences.showHomeAtLaunch){preferences.showHomeAtLaunch = $0}
        showHome.identifier = .init("settings.show-home");add(showHome)
        loginButton = check("Launch at login",value:SMAppService.mainApp.status == .enabled) { [weak self] enabled in
            Task { @MainActor in
                do {
                    if enabled { try SMAppService.mainApp.register() }
                    else { try await SMAppService.mainApp.unregister() }
                } catch { self?.show(error) }
                self?.refresh()
            }
        }
        add(loginButton)
        add(section("Updates"))
        let automatic = check("Automatically check for updates",value:updater?.automaticallyChecksForUpdates ?? false) { [weak self] enabled in
            self?.updater?.automaticallyChecksForUpdates = enabled;self?.refreshUpdates()
        }
        updateCheck = automatic;add(automatic)
        let checkNow = ActionButton(title:"Check for Updates…") { [weak self] in self?.updater?.checkForUpdates(nil);self?.refreshUpdates() }
        updateNow = checkNow;add(checkNow)
        let updateDescription = Self.note("",lines:4)
        updateNote = updateDescription;add(updateDescription)
        add(section("Files & history"))
        let quality = NSSlider(value:preferences.quality,minValue:0.1,maxValue:1,target:self,action:#selector(qualityChanged))
        quality.identifier = .init("settings.jpeg-quality");quality.setAccessibilityLabel("JPEG quality");quality.isEnabled = preferences.jpegByDefault
        let jpeg = check("Compress to JPEG by default",value:preferences.jpegByDefault){preferences.jpegByDefault = $0;quality.isEnabled = $0}
        jpeg.identifier = .init("settings.jpeg-default");add(jpeg);add(row("JPEG quality",control:quality))
        let keep = check("Keep history",value:preferences.historyEnabled){preferences.historyEnabled = $0}
        keep.identifier = .init("settings.keep-history");keep.setAccessibilityLabel("Keep editable screenshot history on this Mac");add(keep)
        add(Self.note("Off by default. When on, Home shows your Recent screenshots, keeping at most 50 captures or 250 MB on this Mac.",lines:3))
        let clear = ActionButton(title:"Clear history…",symbol:"trash") { [weak self] in self?.confirmClearHistory() }
        clear.identifier = .init("settings.clear-history");add(clear)
        let name = NSTextField(string:preferences.filename);name.target = self;name.action = #selector(filenameChanged);name.delegate = self;name.identifier = .init("filename-prefix");name.setAccessibilityLabel("Default screenshot filename");add(row("Filename prefix",control:name))
        let directory = ActionButton(title:"Choose default save folder…",symbol:"folder") { [weak self] in
            let panel = NSOpenPanel();panel.canChooseDirectories = true;panel.canChooseFiles = false;panel.directoryURL = preferences.directory
            if panel.runModal() == .OK,let url = panel.url { preferences.directory = url;self?.refresh() }
        };add(directory)
        let historyDirectory = ActionButton(title:"Choose history folder…",symbol:"clock.arrow.circlepath") { [weak self] in
            let panel = NSOpenPanel();panel.canChooseDirectories = true;panel.canChooseFiles = false
            panel.message = "Velinshot creates its own Velinshot History folder inside your selection. Existing history stays in its current folder."
            panel.directoryURL = preferences.historyDirectory.deletingLastPathComponent()
            if panel.runModal() == .OK,let url = panel.url {
                preferences.historyDirectory = url.appendingPathComponent("Velinshot History",isDirectory:true)
                self?.refresh()
            }
        };add(historyDirectory)
        add(Self.note("Free. No accounts, uploads, analytics or watermark. Capture permissions are controlled by macOS.",lines:3))
    }
    private func confirmClearHistory() {
        let alert = NSAlert();alert.messageText = "Clear screenshot history?";alert.informativeText = "This removes saved captures and their editable state from Velinshot on this Mac. Exported files are kept."
        alert.addButton(withTitle:"Clear History");alert.addButton(withTitle:"Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do { try clearHistory() } catch { show(error) }
    }
    /// Removes every Recent screenshot in the current history folder and tells Home to refresh.
    func clearHistory() throws {
        try HistoryStore(directory:preferences.historyDirectory).clear()
        NotificationCenter.default.post(name:HomeController.historyChanged,object:nil)
    }
    private func refreshEditorRows() {
        let map = preferences.editorShortcuts
        for (action,row) in editorRows {
            let keys = map.keys(for:action)
            row.recorder.label = keys.first?.display ?? "Not set"
            row.also.stringValue = keys.count > 1 ? "also "+keys.dropFirst().map(\.display).joined(separator:", ") : ""
        }
    }
    private func editorRow(_ action:EditorAction) -> NSView {
        let recorder = KeyRecorder(label:"")
        recorder.identifier = .init("shortcut.editor.\(action.rawValue)");recorder.setAccessibilityLabel("Editor shortcut for \(action.name)")
        recorder.onEvent = { [weak self] event in
            let key = EditorKey(event:event)
            guard !key.key.isEmpty,!key.key.unicodeScalars.contains(where:{(0xF700...0xF8FF).contains($0.value)}) else { return "Use a letter, number or symbol" }
            self?.choose(key,for:action);return nil
        }
        let also = Brand.label("",size:11);also.textColor = .secondaryLabelColor
        let message = Self.note("",lines:2);message.textColor = .systemOrange;message.preferredMaxLayoutWidth = 240
        let swap = ActionButton(title:"Swap") { [weak self] in self?.confirmSwap() }
        let cancel = ActionButton(title:"Cancel") { [weak self] in self?.cancelSwap() }
        let notice = NSStackView(views:[message,swap,cancel]);notice.spacing = 8;notice.alignment = .centerY;notice.isHidden = true
        notice.edgeInsets = NSEdgeInsets(top:0,left:14,bottom:8,right:6);notice.setClippingResistancePriority(.defaultLow,for:.horizontal)
        notice.identifier = .init("shortcut.notice.\(action.rawValue)")
        editorRows[action] = (recorder,also,notice,message,swap,cancel)
        let group = NSStackView(views:[shortcutRow(action.name,recorder:recorder,also:also),notice]);group.orientation = .vertical;group.alignment = .leading;group.spacing = 0
        for view in group.arrangedSubviews { view.widthAnchor.constraint(equalTo:group.widthAnchor).isActive = true }
        return group
    }
    /// Makes `key` the primary Editor shortcut for `action`. A clash waits for Swap or Cancel; a fixed macOS key is refused.
    func choose(_ key:EditorKey,for action:EditorAction) {
        var map = preferences.editorShortcuts
        hideNotice()
        do {
            try map.assign(key,to:action,replacing:map.keys(for:action).first)
            preferences.editorShortcuts = map;refresh()
        } catch EditorShortcutError.clash(let other) {
            pendingSwap = (key,action)
            showNotice(for:action,"\(key.display) is already used by \(other.name).",offerSwap:true)
        } catch {
            let command = map.fixedCommand(for:key).map { " for \($0.name)" } ?? ""
            showNotice(for:action,"\(key.display) is a fixed macOS key\(command) and cannot be used.",offerSwap:false)
        }
    }
    func confirmSwap() {
        guard let pending = pendingSwap else { return }
        var map = preferences.editorShortcuts
        map.swap(pending.key,to:pending.action,replacing:map.keys(for:pending.action).first)
        preferences.editorShortcuts = map;hideNotice();refresh()
    }
    func cancelSwap() { hideNotice();refresh() }
    func restoreDefaultShortcuts() {
        preferences.captureShortcut = .capture;preferences.quickCopyShortcut = .quickCopy;preferences.editorShortcuts = EditorShortcutMap()
        hideNotice();refresh()
    }
    private func showNotice(for action:EditorAction,_ text:String,offerSwap:Bool) {
        guard let row = editorRows[action] else { return }
        row.message.stringValue = text;row.swap.isHidden = !offerSwap;row.cancel.isHidden = !offerSwap;row.notice.isHidden = false
    }
    private func hideNotice() { pendingSwap = nil;for row in editorRows.values { row.notice.isHidden = true } }
    private func subheading(_ title:String) -> NSView {
        let label = Brand.label(title,size:12,weight:.medium);label.textColor = .secondaryLabelColor;return label
    }
    private func refreshUpdates() {
        updateCheck?.state = updater?.automaticallyChecksForUpdates == true ? .on : .off
        updateCheck?.isEnabled = updater?.configured == true
        updateNow?.isEnabled = updater?.canCheckForUpdates == true
        updateNote?.stringValue = updater?.settingsDescription ?? "Updates are unavailable in this validation session."
    }
    private func section(_ title:String) -> NSView {
        let label = Brand.label(title,size:13,weight:.semibold)
        let view = NSView();view.addSubview(label);label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([view.heightAnchor.constraint(equalToConstant:30),label.leadingAnchor.constraint(equalTo:view.leadingAnchor),label.bottomAnchor.constraint(equalTo:view.bottomAnchor)])
        return view
    }
    private func row(_ title:String,control:NSView) -> NSView {
        let label = Brand.label(title);let space = NSView();let row = NSStackView(views:[label,space,control]);row.alignment = .centerY
        control.widthAnchor.constraint(equalToConstant:210).isActive = true
        return row
    }
    /// A Shortcuts row: the action name on the left, an optional grey secondary key, then the recorder in the shared right column.
    private func shortcutRow(_ title:String,recorder:KeyRecorder,also:NSTextField? = nil) -> NSView {
        let row = NSView(),label = Brand.label(title);label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        for view in [label,recorder]+[also].compactMap({$0}) { view.translatesAutoresizingMaskIntoConstraints = false;row.addSubview(view) }
        var constraints = [row.heightAnchor.constraint(equalToConstant:34),label.leadingAnchor.constraint(equalTo:row.leadingAnchor,constant:14),label.centerYAnchor.constraint(equalTo:row.centerYAnchor),
                           recorder.trailingAnchor.constraint(equalTo:row.trailingAnchor,constant:-6),recorder.centerYAnchor.constraint(equalTo:row.centerYAnchor),recorder.widthAnchor.constraint(equalToConstant:Self.recorderWidth)]
        if let also {
            also.setContentCompressionResistancePriority(.defaultHigh+1,for:.horizontal)
            constraints += [also.trailingAnchor.constraint(equalTo:recorder.leadingAnchor,constant:-8),also.centerYAnchor.constraint(equalTo:row.centerYAnchor),also.leadingAnchor.constraint(greaterThanOrEqualTo:label.trailingAnchor,constant:8)]
        } else { constraints.append(label.trailingAnchor.constraint(lessThanOrEqualTo:recorder.leadingAnchor,constant:-8)) }
        NSLayoutConstraint.activate(constraints)
        return row
    }
    /// Groups rows on one quiet filled card, with no stroke.
    private func card(_ rows:[NSView],identifier:String) -> NSView {
        let card = SettingsCard();card.identifier = .init(identifier)
        let stack = NSStackView(views:rows);stack.orientation = .vertical;stack.alignment = .leading;stack.spacing = 0
        stack.edgeInsets = NSEdgeInsets(top:4,left:0,bottom:4,right:0);card.addSubview(stack);stack.pin(to:card)
        for row in rows { row.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive = true }
        return card
    }
    /// A secondary note that wraps to the Settings column instead of widening the window.
    static func note(_ text:String,lines:Int) -> NSTextField {
        let label = WrappingLabel(wrappingLabelWithString:text);label.font = .systemFont(ofSize:11);label.textColor = .secondaryLabelColor
        label.maximumNumberOfLines = lines;label.lineBreakMode = .byWordWrapping;label.isSelectable = false
        label.setContentCompressionResistancePriority(.defaultLow,for:.horizontal);label.setContentHuggingPriority(.defaultLow,for:.horizontal)
        return label
    }
    private func check(_ title:String,value:Bool,onChange:@escaping(Bool)->Void) -> NSButton {
        let button = CheckButton(title:title,value:value,onChange:onChange);button.font = .systemFont(ofSize:12);return button
    }
    @objc private func qualityChanged(_ sender:NSSlider) { preferences.quality = sender.doubleValue }
    @objc private func filenameChanged(_ sender:NSTextField) { preferences.filename = sender.stringValue }
    func controlTextDidChange(_ notification:Notification) { if let field = notification.object as? NSTextField,field.identifier?.rawValue == "filename-prefix" { preferences.filename = field.stringValue } }
    private func show(_ error:Error) { let alert = NSAlert(error:error);if let window { alert.beginSheetModal(for:window) } }
}

/// Keeps its wrap width equal to its laid-out width, so long text wraps under Auto Layout.
final class WrappingLabel: NSTextField {
    override func layout() {
        super.layout()
        if abs(preferredMaxLayoutWidth-bounds.width) > 0.5 { preferredMaxLayoutWidth = bounds.width;invalidateIntrinsicContentSize() }
    }
}

/// One App icon preset in Settings: the icon over its name, ringed in the accent color when chosen.
final class AppIconTile: NSButton {
    let choice:AppIconChoice
    private let onChoose:()->Void
    var selected = false { didSet { needsDisplay = true;setAccessibilityValue(selected);state = selected ? .on : .off } }
    init(choice:AppIconChoice,onChoose:@escaping()->Void) {
        self.choice = choice;self.onChoose = onChoose
        super.init(frame:.zero)
        isBordered = false;setButtonType(.toggle)
        let name = NSAttributedString(string:choice.title,attributes:[.font:NSFont.systemFont(ofSize:11),.foregroundColor:NSColor.labelColor])
        attributedTitle = name;attributedAlternateTitle = name
        image = choice.image();image?.size = NSSize(width:64,height:64);imagePosition = .imageAbove;imageScaling = .scaleProportionallyDown
        target = self;action = #selector(choose)
        identifier = .init("settings.app-icon.\(choice.rawValue)")
        setAccessibilityRole(.radioButton);setAccessibilityLabel("\(choice.title) app icon")
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant:92),heightAnchor.constraint(equalToConstant:96)])
    }
    required init?(coder:NSCoder) { fatalError("init(coder:) is unavailable") }
    @objc private func choose() { onChoose() }
    override func draw(_ dirtyRect:NSRect) {
        let shape = NSBezierPath(roundedRect:bounds.insetBy(dx:1.5,dy:1.5),xRadius:12,yRadius:12)
        if selected {
            NSColor.controlAccentColor.withAlphaComponent(0.14).setFill();shape.fill()
            NSColor.controlAccentColor.setStroke();shape.lineWidth = 2;shape.stroke()
        }
        super.draw(dirtyRect)
    }
}

/// A Settings group: a soft rounded fill with no stroked border.
final class SettingsCard: NSView {
    override func draw(_ dirtyRect:NSRect) {
        NSColor.quaternarySystemFill.setFill();NSBezierPath(roundedRect:bounds,xRadius:10,yRadius:10).fill()
    }
}

final class CheckButton: NSButton {
    let onChange:(Bool)->Void
    init(title:String,value:Bool,onChange:@escaping(Bool)->Void) {
        self.onChange = onChange
        super.init(frame:.zero);self.title = title;setButtonType(.switch);state = value ? .on : .off;target = self;action = #selector(toggle)
    }
    required init?(coder:NSCoder) { fatalError("init(coder:) is unavailable") }
    @objc private func toggle() { onChange(state == .on) }
}

/// A button that records the next key press. `onEvent` takes the press and returns nil, or returns a prompt to keep recording. Esc cancels.
class KeyRecorder: NSButton {
    var label:String { didSet { if !recording { title = label } } }
    var onEvent:((NSEvent)->String?)?
    var onRecordingChange:((Bool)->Void)?
    private var monitor:Any?
    private var windowObserver:NSObjectProtocol?
    private(set) var recording = false
    init(label:String) {
        self.label = label
        super.init(frame:.zero);title = label;bezelStyle = .rounded;target = self;action = #selector(record)
        (cell as? NSButtonCell)?.lineBreakMode = .byTruncatingTail
        setAccessibilityLabel("Record keyboard shortcut")
    }
    required init?(coder:NSCoder) { fatalError("init(coder:) is unavailable") }
    deinit { if let monitor { NSEvent.removeMonitor(monitor) };if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) } }
    @objc private func record() {
        if recording { stop();return }
        recording = true;title = "Press a key… Esc cancels"
        onRecordingChange?(true)
        windowObserver = NotificationCenter.default.addObserver(forName:NSWindow.didResignKeyNotification,object:window,queue:.main) { [weak self] _ in self?.stop() }
        monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in self?.receive(event);return self == nil ? event : nil }
    }
    /// Handles one key press while recording.
    func receive(_ event:NSEvent) {
        guard recording else { return }
        if event.keyCode == 53 { stop();return }
        if let prompt = onEvent?(event) { title = prompt } else { stop() }
    }
    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) };monitor = nil
        if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) };windowObserver = nil
        let wasRecording = recording
        recording = false;title = label
        if wasRecording { onRecordingChange?(false) }
    }
    override func viewWillMove(toWindow newWindow:NSWindow?) { if newWindow == nil { stop() };super.viewWillMove(toWindow:newWindow) }
}

/// Records a Global shortcut, which must include ⌘ or ⌃.
final class ShortcutRecorder: KeyRecorder {
    var shortcut:AppShortcut { didSet { label = shortcut.display } }
    init(shortcut:AppShortcut,onChange:@escaping(AppShortcut)->Void) {
        self.shortcut = shortcut
        super.init(label:shortcut.display)
        onEvent = { [weak self] event in
            guard let value = AppShortcut(event:event) else { return "Include ⌘ or ⌃" }
            self?.shortcut = value;onChange(value);return nil
        }
    }
    required init?(coder:NSCoder) { fatalError("init(coder:) is unavailable") }
}

extension FixedEditorCommand {
    var name:String {
        switch self {
        case .undo:return "Undo"
        case .redo:return "Redo"
        case .open:return "Open"
        case .paste:return "Paste"
        case .selectAll:return "Select All"
        case .zoomIn:return "Zoom In"
        case .zoomOut:return "Zoom Out"
        case .zoomToFit:return "Fit to Preview"
        case .cancel:return "Cancel"
        case .deleteSelection:return "Delete"
        case .nextMark:return "Next mark"
        case .inspectorSection(let index):return "inspector section \(index+1)"
        }
    }
}
