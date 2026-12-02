import AppKit
import ImageIO
import VelinshotCore

/// Home: the window you land on. Capture, Open and Paste sit above a grid of Recent screenshots.
/// Thumbnails are decoded only for cards on screen, and every one is dropped when Home closes.
final class HomeController: NSWindowController,NSWindowDelegate,NSCollectionViewDataSource,NSCollectionViewDelegate,NSCollectionViewDelegateFlowLayout {
    /// Posted after a Recent screenshot is added, deleted or cleared, so an open Home refreshes.
    static let historyChanged = Notification.Name("VelinshotHistoryChanged")
    enum Content:Equatable { case historyOff,empty,grid,unreadable }
    var onCapture:(()->Void)?
    var onOpen:(()->Void)?
    var onPaste:(()->Void)?
    var onSettings:(()->Void)?
    var onOpenEntry:((CGImage,EditState,HistoryEntry)->Void)?
    /// The capture Global shortcut's registration failure, if any.
    var captureError:()->String? = { nil }
    var pasteboard = NSPasteboard.general
    private let preferences:AppSettings
    private var store:HistoryStore { HistoryStore(directory:preferences.historyDirectory) }
    private(set) var entries:[HistoryEntry] = []
    private(set) var content:Content = .historyOff
    private(set) var isOpen = false
    let collection = RecentGridView()
    let captureButton = StudioButton("Capture",symbol:"viewfinder",kind:.primary) {}
    let openButton = StudioButton("Open…",symbol:"folder",kind:.secondary) {}
    let pasteButton = StudioButton("Paste",symbol:"doc.on.clipboard",kind:.secondary) {}
    let settingsButton = StudioButton("Settings",symbol:"gearshape") {}
    let warning = ActionButton(title:"",symbol:"exclamationmark.triangle.fill") {}
    let hint = Brand.label("",size:13)
    let emptyState = NSStackView()
    private let emptyBody = Brand.label("",size:13)
    private let sectionTitle = Brand.label("Recent screenshots",size:15,weight:.semibold)
    private let countLabel = Brand.label("",size:13)
    private let scroll = NSScrollView()
    private var pending:Set<UUID> = []
    /// Thumbnails of cards on screen during a reload, so a live update does not flash empty cards.
    private var carried:[UUID:RecentThumbnail] = [:]
    private var generation = 0
    private let thumbnailQueue = DispatchQueue(label:"app.velinshot.home-thumbnails",qos:.utility)
    private let loader = LatestImageWork<(CGImage,EditState)>()
    private let copier = LatestImageWork<(CGImage,CGSize)>()
    private var observers:[NSObjectProtocol] = []
    private static let dates:DateFormatter = { let formatter = DateFormatter();formatter.dateStyle = .medium;formatter.timeStyle = .short;formatter.doesRelativeDateFormatting = true;return formatter }()

    init(preferences:AppSettings = .shared) {
        self.preferences = preferences
        let window = NSWindow(contentRect:CGRect(x:0,y:0,width:880,height:620),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title = "Velinshot";window.titleVisibility = .hidden;window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false;window.contentMinSize = NSSize(width:600,height:460)
        super.init(window:window)
        window.delegate = self
        build()
        window.center()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName:Self.historyChanged,object:nil,queue:.main) { [weak self] _ in self?.reload() })
        observers.append(center.addObserver(forName:AppSettings.changed,object:preferences,queue:.main) { [weak self] _ in self?.reload() })
    }
    required init?(coder:NSCoder) { fatalError("init(coder:) is unavailable") }
    deinit { observers.forEach{NotificationCenter.default.removeObserver($0)} }

    override func showWindow(_ sender:Any?) {
        open();NSApp.setActivationPolicy(.regular);super.showWindow(sender);window?.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
    }
    /// Marks Home open and reads Recent screenshots. Showing the window is separate so checks stay offscreen.
    func open() { isOpen = true;reload() }

    private func build() {
        guard let window else { return }
        let root = StudioSurface();window.contentView = root
        captureButton.actionHandler = { [weak self] in self?.onCapture?() }
        openButton.actionHandler = { [weak self] in self?.onOpen?() };openButton.toolTip = "Open an image file"
        pasteButton.actionHandler = { [weak self] in self?.onPaste?() };pasteButton.toolTip = "Open the image on the clipboard"
        settingsButton.actionHandler = { [weak self] in self?.onSettings?() }
        warning.actionHandler = { [weak self] in self?.onSettings?() }
        warning.isBordered = false;warning.contentTintColor = .systemOrange;warning.identifier = .init("home.shortcut-warning")
        let heading = Brand.label("A good screenshot. In a moment.",size:26,weight:.semibold)
        heading.lineBreakMode = .byTruncatingTail;heading.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        let subline = Brand.label("Capture, frame, mark it up. Copy and carry on.",size:13);subline.textColor = .secondaryLabelColor
        let actions = NSStackView(views:[captureButton,openButton,pasteButton]);actions.spacing = 10
        let header = NSStackView(views:[heading,subline,actions,warning]);header.orientation = .vertical;header.alignment = .leading;header.spacing = 6
        header.setCustomSpacing(22,after:subline);header.setCustomSpacing(14,after:actions)
        countLabel.textColor = .tertiaryLabelColor;countLabel.font = .monospacedDigitSystemFont(ofSize:13,weight:.regular)
        let section = NSStackView(views:[sectionTitle,countLabel]);section.spacing = 8;section.alignment = .firstBaseline
        hint.textColor = .secondaryLabelColor;hint.maximumNumberOfLines = 1;hint.lineBreakMode = .byTruncatingTail;hint.identifier = .init("home.history-hint")
        hint.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        let layout = NSCollectionViewFlowLayout();layout.minimumInteritemSpacing = 20;layout.minimumLineSpacing = 26
        layout.sectionInset = NSEdgeInsets(top:6,left:12,bottom:32,right:12)
        collection.collectionViewLayout = layout;collection.dataSource = self;collection.delegate = self
        collection.isSelectable = true;collection.backgroundColors = [.clear];collection.setAccessibilityLabel("Recent screenshots")
        collection.register(RecentScreenshotItem.self,forItemWithIdentifier:RecentScreenshotItem.identifier)
        collection.menuProvider = { [weak self] index in self?.contextMenu(for:index) }
        scroll.documentView = collection;scroll.drawsBackground = false;scroll.hasVerticalScroller = true;scroll.autohidesScrollers = true
        let symbol = NSImageView(image:Brand.symbol("photo.on.rectangle.angled",size:34) ?? NSImage());symbol.contentTintColor = .tertiaryLabelColor
        let emptyTitle = Brand.label("No screenshots yet",size:15,weight:.semibold)
        emptyBody.textColor = .secondaryLabelColor;emptyBody.alignment = .center
        for view in [symbol,emptyTitle,emptyBody] { emptyState.addArrangedSubview(view) }
        emptyState.orientation = .vertical;emptyState.alignment = .centerX;emptyState.spacing = 8;emptyState.setCustomSpacing(14,after:symbol)
        emptyState.identifier = .init("home.empty")
        for view in [header,settingsButton,section,hint,scroll,emptyState] as [NSView] { root.addSubview(view);view.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo:root.topAnchor,constant:58),header.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:36),
            header.trailingAnchor.constraint(lessThanOrEqualTo:settingsButton.leadingAnchor,constant:-16),
            settingsButton.centerYAnchor.constraint(equalTo:heading.centerYAnchor),settingsButton.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-28),
            section.topAnchor.constraint(equalTo:header.bottomAnchor,constant:34),section.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:36),
            hint.topAnchor.constraint(equalTo:section.topAnchor),hint.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:36),hint.trailingAnchor.constraint(lessThanOrEqualTo:root.trailingAnchor,constant:-36),
            scroll.topAnchor.constraint(equalTo:section.bottomAnchor,constant:12),scroll.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:24),
            scroll.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-24),scroll.bottomAnchor.constraint(equalTo:root.bottomAnchor),
            emptyState.centerXAnchor.constraint(equalTo:scroll.centerXAnchor),emptyState.centerYAnchor.constraint(equalTo:scroll.centerYAnchor,constant:-24),
            emptyState.leadingAnchor.constraint(greaterThanOrEqualTo:root.leadingAnchor,constant:36)
        ])
    }

    /// Shows the current capture Global shortcut and, when it failed to register, a visible warning.
    func refreshShortcut() {
        let display = preferences.captureShortcut.display
        captureButton.shortcut = display;captureButton.setAccessibilityLabel("Capture, \(display)")
        captureButton.toolTip = "Capture an area of the screen (\(display))"
        emptyBody.stringValue = "Press \(display) to capture. Your screenshots will appear here."
        let failed = captureError() != nil
        warning.title = failed ? "Could not register \(display). Choose another shortcut in Settings." : ""
        warning.isHidden = !failed
    }
    func reload() {
        guard isOpen else { return }
        refreshShortcut()
        if !preferences.historyEnabled { entries = [];content = .historyOff;hint.stringValue = "History is off. Turn on Keep history in Settings to see Recent screenshots here." }
        else {
            do { entries = try store.entries();content = entries.isEmpty ? .empty : .grid }
            catch { entries = [];content = .unreadable;hint.stringValue = "Recent screenshots could not be read. \(error.localizedDescription)" }
        }
        let showing = content == .grid || content == .empty
        sectionTitle.isHidden = !showing;countLabel.isHidden = content != .grid;hint.isHidden = showing
        countLabel.stringValue = "\(entries.count)";emptyState.isHidden = content != .empty;scroll.isHidden = content != .grid
        carried = Dictionary(uniqueKeysWithValues:collection.visibleItems().compactMap{($0 as? RecentScreenshotItem)?.thumbnail}.map{($0.id,$0)})
        collection.reloadData();collection.collectionViewLayout?.invalidateLayout()
        DispatchQueue.main.async { [weak self] in self?.carried = [:] }
    }
    /// Drops every thumbnail and decoded entry. Home costs nothing while closed.
    private func release() {
        isOpen = false;generation += 1;pending.removeAll();carried.removeAll()
        loader.cancel();copier.cancel()
        for item in collection.visibleItems() { (item as? RecentScreenshotItem)?.thumbnail = nil }
        entries = [];collection.reloadData()
    }
    func windowWillClose(_ notification:Notification) { release() }
    func windowDidResize(_ notification:Notification) { collection.collectionViewLayout?.invalidateLayout() }
    /// Cards currently holding a decoded thumbnail.
    var loadedThumbnailCount:Int { collection.visibleItems().filter{($0 as? RecentScreenshotItem)?.thumbnail != nil}.count }

    // MARK: Grid
    func numberOfSections(in collectionView:NSCollectionView) -> Int { 1 }
    func collectionView(_ collectionView:NSCollectionView,numberOfItemsInSection section:Int) -> Int { entries.count }
    func collectionView(_ collectionView:NSCollectionView,itemForRepresentedObjectAt indexPath:IndexPath) -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier:RecentScreenshotItem.identifier,for:indexPath)
        guard let card = item as? RecentScreenshotItem,entries.indices.contains(indexPath.item) else { return item }
        let entry = entries[indexPath.item]
        card.entryID = entry.id
        card.show(date:Self.dates.string(from:entry.createdAt),size:"\(Int((CGFloat(entry.width)/entry.pointScale).rounded())) × \(Int((CGFloat(entry.height)/entry.pointScale).rounded()))")
        if card.thumbnail?.id != entry.id { card.thumbnail = carried[entry.id] }
        if card.thumbnail == nil { requestThumbnail(entry) }
        return item
    }
    func collectionView(_ collectionView:NSCollectionView,didEndDisplaying item:NSCollectionViewItem,forRepresentedObjectAt indexPath:IndexPath) {
        (item as? RecentScreenshotItem)?.thumbnail = nil
    }
    func collectionView(_ collectionView:NSCollectionView,layout collectionViewLayout:NSCollectionViewLayout,sizeForItemAt indexPath:IndexPath) -> NSSize { cardSize }
    /// Columns reflow with the window: as many cards of at least 210pt as fit, sharing the width evenly.
    var cardSize:NSSize {
        let available = max(180,scroll.contentView.bounds.width-24)
        let columns = max(1,Int((available+20)/(210+20)))
        let width = floor((available-CGFloat(columns-1)*20)/CGFloat(columns))
        return NSSize(width:width,height:round(width*0.64)+46)
    }
    func collectionView(_ collectionView:NSCollectionView,didSelectItemsAt indexPaths:Set<IndexPath>) {
        if let index = indexPaths.first?.item { openEntry(at:index) }
        collectionView.deselectAll(nil)
    }
    private func requestThumbnail(_ entry:HistoryEntry) {
        guard isOpen,!pending.contains(entry.id) else { return }
        pending.insert(entry.id)
        let url = preferences.historyDirectory.appendingPathComponent(entry.imageFile),ticket = generation,id = entry.id
        thumbnailQueue.async { [weak self] in
            let image = autoreleasepool { () -> CGImage? in
                guard let source = CGImageSourceCreateWithURL(url as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary) else { return nil }
                return CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceShouldCacheImmediately:true,kCGImageSourceThumbnailMaxPixelSize:640] as CFDictionary)
            }
            DispatchQueue.main.async { self?.install(image,for:id,ticket:ticket) }
        }
    }
    /// A finished thumbnail goes only to a card still on screen; otherwise it is dropped.
    private func install(_ image:CGImage?,for id:UUID,ticket:Int) {
        guard ticket == generation else { return }
        pending.remove(id)
        guard isOpen,let image,let index = entries.firstIndex(where:{$0.id == id}),
              let item = collection.item(at:IndexPath(item:index,section:0)) as? RecentScreenshotItem,item.entryID == id else { return }
        item.thumbnail = RecentThumbnail(id:id,image:image)
    }

    // MARK: Actions
    func openEntry(at index:Int) {
        guard entries.indices.contains(index) else { return }
        let entry = entries[index],store = store
        loader.submit(work:{ _ in try store.load(entry) }) { [weak self] result in
            guard let self,store.directory == self.preferences.historyDirectory else { return }
            switch result {
            case .success(let (image,state)):self.onOpenEntry?(image,state,entry)
            case .failure(let error):self.show(error)
            }
        }
    }
    func contextMenu(for index:Int) -> NSMenu? {
        guard entries.indices.contains(index) else { return nil }
        let menu = NSMenu(title:"Recent screenshot");menu.autoenablesItems = false
        for (title,symbol,action) in [("Copy","doc.on.doc",#selector(copyEntry(_:))),("Show in Finder","folder",#selector(showEntryInFinder(_:))),("Delete","trash",#selector(deleteEntry(_:)))] {
            if title == "Delete" { menu.addItem(.separator()) }
            let item = NSMenuItem(title:title,action:action,keyEquivalent:"");item.target = self;item.image = Brand.symbol(symbol);item.representedObject = entries[index].id
            menu.addItem(item)
        }
        return menu
    }
    private func entry(for sender:Any?) -> HistoryEntry? {
        guard let id = (sender as? NSMenuItem)?.representedObject as? UUID else { return nil }
        return entries.first{$0.id == id}
    }
    /// Copies the finished screenshot, with its edits, at its true on-screen size.
    @objc func copyEntry(_ sender:Any?) {
        guard let entry = entry(for:sender) else { return }
        let store = store,board = pasteboard
        copier.submit(work:{ _ in
            let (image,state) = try store.load(entry)
            let output = try CanvasRenderer.render(source:image,state:state,backgroundImage:AppDelegate.backgroundImage(for:state.style.backgroundAssetID))
            return (output,ClipboardImage.pointSize(of:output,source:image,state:state,scale:entry.pointScale))
        }) { [weak self] result in
            switch result {
            case .success(let (output,size)):if !ClipboardImage.write(output,pointSize:size,to:board) { self?.show(VelinshotError.invalidImage("Clipboard is busy. Try again.")) }
            case .failure(let error):self?.show(error)
            }
        }
    }
    @objc func showEntryInFinder(_ sender:Any?) {
        guard let entry = entry(for:sender) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([preferences.historyDirectory.appendingPathComponent(entry.imageFile)])
    }
    @objc func deleteEntry(_ sender:Any?) {
        guard let entry = entry(for:sender) else { return }
        do { try store.delete(entry);NotificationCenter.default.post(name:Self.historyChanged,object:nil) } catch { show(error) }
    }
    private func show(_ error:Error) {
        let alert = NSAlert(error:error)
        if let window,window.isVisible { alert.beginSheetModal(for:window) } else { NSApp.activate(ignoringOtherApps:true);alert.runModal() }
    }
}

/// A decoded thumbnail owned by the one card showing it.
final class RecentThumbnail {
    let id:UUID
    let image:CGImage
    init(id:UUID,image:CGImage) { self.id = id;self.image = image }
}

/// Right-click resolves the card under the pointer.
final class RecentGridView:NSCollectionView {
    var menuProvider:((Int)->NSMenu?)?
    override func menu(for event:NSEvent) -> NSMenu? {
        guard let index = indexPathForItem(at:convert(event.locationInWindow,from:nil))?.item else { return nil }
        return menuProvider?(index)
    }
}

final class RecentScreenshotItem:NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("RecentScreenshot")
    private let card = RecentCardView()
    var entryID:UUID?
    var thumbnail:RecentThumbnail? { didSet { card.picture.image = thumbnail?.image } }
    override func loadView() { view = card }
    override func prepareForReuse() { super.prepareForReuse();thumbnail = nil;entryID = nil }
    func show(date:String,size:String) {
        card.title.stringValue = date;card.detail.stringValue = size
        card.setAccessibilityLabel("Screenshot, \(size), \(date)")
    }
}

/// A soft mat with a shadow and the screenshot fitted inside; no stroked border.
final class RecentCardView:NSView {
    let mat = RecentMat()
    let picture = RecentPicture()
    let title = Brand.label("",size:12,weight:.medium)
    let detail = Brand.label("",size:11)
    private var tracking:NSTrackingArea?
    override init(frame:NSRect) {
        super.init(frame:frame)
        detail.textColor = .secondaryLabelColor;detail.font = .monospacedDigitSystemFont(ofSize:11,weight:.regular)
        title.lineBreakMode = .byTruncatingTail;title.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        mat.addSubview(picture)
        for view in [mat,picture,title,detail] { view.translatesAutoresizingMaskIntoConstraints = false }
        for view in [mat,title,detail] { addSubview(view) }
        NSLayoutConstraint.activate([
            mat.topAnchor.constraint(equalTo:topAnchor),mat.leadingAnchor.constraint(equalTo:leadingAnchor),mat.trailingAnchor.constraint(equalTo:trailingAnchor),
            mat.bottomAnchor.constraint(equalTo:bottomAnchor,constant:-46),
            picture.topAnchor.constraint(equalTo:mat.topAnchor,constant:12),picture.leadingAnchor.constraint(equalTo:mat.leadingAnchor,constant:12),
            picture.trailingAnchor.constraint(equalTo:mat.trailingAnchor,constant:-12),picture.bottomAnchor.constraint(equalTo:mat.bottomAnchor,constant:-12),
            title.topAnchor.constraint(equalTo:mat.bottomAnchor,constant:10),title.leadingAnchor.constraint(equalTo:leadingAnchor,constant:2),title.trailingAnchor.constraint(lessThanOrEqualTo:trailingAnchor),
            detail.topAnchor.constraint(equalTo:title.bottomAnchor,constant:2),detail.leadingAnchor.constraint(equalTo:leadingAnchor,constant:2)
        ])
        setAccessibilityElement(true);setAccessibilityRole(.button)
    }
    required init?(coder:NSCoder) { fatalError("init(coder:) is unavailable") }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.activeInKeyWindow,.inVisibleRect],owner:self,userInfo:nil)
        addTrackingArea(area);tracking = area
    }
    override func mouseEntered(with event:NSEvent) { mat.hovered = true }
    override func mouseExited(with event:NSEvent) { mat.hovered = false }
}

final class RecentMat:NSView {
    var hovered = false { didSet { needsDisplay = true } }
    override init(frame:NSRect) { super.init(frame:frame);wantsLayer = true }
    required init?(coder:NSCoder) { fatalError("init(coder:) is unavailable") }
    override var wantsUpdateLayer:Bool { true }
    override func updateLayer() {
        guard let layer else { return }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let dark = effectiveAppearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua
            layer.backgroundColor = (hovered ? StudioPalette.field.blended(withFraction:0.35,of:StudioPalette.accent.withAlphaComponent(0.25)) ?? StudioPalette.field : StudioPalette.field).cgColor
            layer.cornerRadius = 12;layer.cornerCurve = .continuous
            layer.shadowColor = NSColor.black.cgColor;layer.shadowOffset = CGSize(width:0,height:-2)
            layer.shadowRadius = hovered ? 12 : 7;layer.shadowOpacity = Float(dark ? 0.38 : (hovered ? 0.14 : 0.08))
        }
    }
}

/// Draws the screenshot fitted to its box with small continuous corners.
final class RecentPicture:NSView {
    var image:CGImage? { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect:NSRect) {
        guard let image,let context = NSGraphicsContext.current?.cgContext else { return }
        let size = CGSize(width:image.width,height:image.height)
        let factor = min(bounds.width/max(1,size.width),bounds.height/max(1,size.height))
        let fitted = CGRect(x:bounds.midX-size.width*factor/2,y:bounds.midY-size.height*factor/2,width:size.width*factor,height:size.height*factor).integral
        context.saveGState()
        context.addPath(CGPath(roundedRect:fitted,cornerWidth:min(5,fitted.width/2),cornerHeight:min(5,fitted.height/2),transform:nil));context.clip()
        context.interpolationQuality = .high;context.draw(image,in:fitted)
        context.restoreGState()
    }
}
