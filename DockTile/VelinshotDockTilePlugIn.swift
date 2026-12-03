import AppKit

/// Draws the chosen App icon on Velinshot's Dock tile while the app is closed. The Dock loads this
/// plug-in for a pinned Velinshot; the running app sets its own icon instead. Dark, the default and the
/// bundled icon, needs no drawing. Images are the app's Resources/AppIcon-*.png, beside this plug-in.
@objc(VelinshotDockTilePlugIn)
final class VelinshotDockTilePlugIn: NSObject, NSDockTilePlugIn {
    /// The app's preferences domain; checks point it at an isolated suite.
    @objc var preferencesDomain = "com.jacknelson.velinshot"
    private var observer: NSObjectProtocol?
    private weak var tile: NSDockTile?

    func setDockTile(_ dockTile: NSDockTile?) {
        tile = dockTile
        if let observer { DistributedNotificationCenter.default().removeObserver(observer);self.observer = nil }
        guard dockTile != nil else { return }
        observer = DistributedNotificationCenter.default().addObserver(forName:Notification.Name("com.jacknelson.velinshot.appIconChanged"),object:nil,queue:.main) { [weak self] _ in self?.redraw() }
        redraw()
    }

    /// The chosen preset's name, or nil for the default Dark icon.
    @objc var chosenPreset: String? {
        CFPreferencesAppSynchronize(preferencesDomain as CFString)
        guard let value = CFPreferencesCopyAppValue("appIcon" as CFString, preferencesDomain as CFString) as? String,
              ["light","tinted"].contains(value) else { return nil }
        return value
    }

    private func redraw() {
        guard let tile else { return }
        // PlugIns/VelinshotDock.docktileplugin -> Contents/Resources
        let resources = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources")
        if let preset = chosenPreset, let image = NSImage(contentsOf: resources.appendingPathComponent("AppIcon-\(preset.capitalized).png")) {
            let view = NSImageView(image: image);view.imageScaling = .scaleProportionallyUpOrDown
            tile.contentView = view
        } else {
            tile.contentView = nil
        }
        tile.display()
    }

    deinit { if let observer { DistributedNotificationCenter.default().removeObserver(observer) } }
}
