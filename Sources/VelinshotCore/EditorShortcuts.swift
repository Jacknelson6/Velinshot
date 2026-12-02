import Foundation

/// A remappable Editor shortcut action: a tool, copy or save.
public enum EditorAction: String, CaseIterable, Codable, Sendable {
    case select, pen, arrow, rectangle, ellipse, text, highlighter, blur, redact, number, crop, line, copy, save
}

/// A standard macOS Editor key that is never offered for remapping.
public enum FixedEditorCommand: Equatable, Sendable {
    case undo, redo, open, paste, selectAll, zoomIn, zoomOut, zoomToFit, cancel, deleteSelection, nextMark
    case inspectorSection(Int)
}

/// One key press: a lowercased key character (or a named special key) plus modifier flags.
public struct EditorKey: Hashable, Codable, Sendable {
    public struct Modifiers: OptionSet, Hashable, Codable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let command = Modifiers(rawValue: 1)
        public static let shift = Modifiers(rawValue: 2)
        public static let option = Modifiers(rawValue: 4)
        public static let control = Modifiers(rawValue: 8)
    }
    public let key: String
    public let modifiers: Modifiers
    public init(_ key: String, modifiers: Modifiers = []) { self.key = key.lowercased(); self.modifiers = modifiers }
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try container.decode(String.self, forKey: .key), modifiers: Modifiers(rawValue: try container.decode(UInt8.self, forKey: .modifiers)))
    }
    public static let escape = EditorKey("esc"), delete = EditorKey("delete"), forwardDelete = EditorKey("forwarddelete"), tab = EditorKey("tab")
    public var display: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        let names = ["esc": "Esc", "delete": "⌫", "forwarddelete": "⌦", "tab": "⇥"]
        return text + (names[key] ?? key.uppercased())
    }
}

public enum EditorShortcutError: Error, Equatable {
    case fixed
    case clash(EditorAction)
}

/// The single source of truth for which Editor shortcut a key means. Persists only what differs from the defaults.
public struct EditorShortcutMap: Equatable, Codable, Sendable {
    public static let defaults: [EditorAction: [EditorKey]] = [
        .select: [EditorKey("v")], .pen: [EditorKey("d")], .arrow: [EditorKey("a"), EditorKey("1")], .rectangle: [EditorKey("r")],
        .ellipse: [EditorKey("e")], .text: [EditorKey("t"), EditorKey("2")], .highlighter: [EditorKey("h")], .blur: [EditorKey("b")],
        .redact: [EditorKey("k")], .number: [EditorKey("n")], .crop: [EditorKey("x")], .line: [EditorKey("l")],
        .copy: [EditorKey("c"), EditorKey("c", modifiers: .command)], .save: [EditorKey("s"), EditorKey("s", modifiers: .command)],
    ]
    public static let fixed: [EditorKey: FixedEditorCommand] = [
        EditorKey("z", modifiers: .command): .undo, EditorKey("z", modifiers: [.command, .shift]): .redo,
        EditorKey("o", modifiers: .command): .open, EditorKey("v", modifiers: .command): .paste, EditorKey("a", modifiers: .command): .selectAll,
        EditorKey("+", modifiers: .command): .zoomIn, EditorKey("=", modifiers: .command): .zoomIn,
        EditorKey("-", modifiers: .command): .zoomOut, EditorKey("0", modifiers: .command): .zoomToFit,
        EditorKey("1", modifiers: .command): .inspectorSection(0), EditorKey("2", modifiers: .command): .inspectorSection(1), EditorKey("3", modifiers: .command): .inspectorSection(2),
        .escape: .cancel, .delete: .deleteSelection, .forwardDelete: .deleteSelection, .tab: .nextMark,
    ]
    private var bindings: [EditorAction: [EditorKey]]
    public init() { bindings = Self.defaults }

    public func isFixed(_ key: EditorKey) -> Bool { Self.fixed[key] != nil }
    public func fixedCommand(for key: EditorKey) -> FixedEditorCommand? { Self.fixed[key] }
    public func action(for key: EditorKey) -> EditorAction? {
        guard !isFixed(key) else { return nil }
        return EditorAction.allCases.first { bindings[$0, default: []].contains(key) }
    }
    public func keys(for action: EditorAction) -> [EditorKey] { bindings[action, default: []] }
    /// The other action that already uses `key`, if any.
    public func conflict(for key: EditorKey, excluding action: EditorAction) -> EditorAction? {
        EditorAction.allCases.first { $0 != action && bindings[$0, default: []].contains(key) }
    }
    /// Gives `key` to `action`, in place of `old` when given, otherwise as an extra key. Throws without changing anything on a fixed key or a clash.
    public mutating func assign(_ key: EditorKey, to action: EditorAction, replacing old: EditorKey? = nil) throws {
        if isFixed(key) { throw EditorShortcutError.fixed }
        if let other = conflict(for: key, excluding: action) { throw EditorShortcutError.clash(other) }
        place(key, on: action, replacing: old)
    }
    /// Like `assign`, but takes `key` from the clashing action, which gets `old` in its place (or just loses `key` when `old` is nil). Fixed keys are ignored.
    public mutating func swap(_ key: EditorKey, to action: EditorAction, replacing old: EditorKey? = nil) {
        guard !isFixed(key) else { return }
        if let other = conflict(for: key, excluding: action) {
            var keys = bindings[other, default: []]
            if let index = keys.firstIndex(of: key) { if let old, !keys.contains(old) { keys[index] = old } else { keys.remove(at: index) } }
            bindings[other] = keys
        }
        place(key, on: action, replacing: old)
    }
    public mutating func remove(_ key: EditorKey, from action: EditorAction) { bindings[action]?.removeAll { $0 == key } }
    public mutating func reset() { bindings = Self.defaults }
    /// Restores one action's default keys, taking them back from any action that borrowed them.
    public mutating func reset(_ action: EditorAction) {
        let keys = Self.defaults[action, default: []]
        for other in EditorAction.allCases where other != action { bindings[other]?.removeAll { keys.contains($0) } }
        bindings[action] = keys
    }
    /// Actions whose keys differ from the defaults.
    public var overrides: [EditorAction: [EditorKey]] { bindings.filter { Self.defaults[$0.key, default: []] != $0.value } }

    private mutating func place(_ key: EditorKey, on action: EditorAction, replacing old: EditorKey?) {
        var keys = bindings[action, default: []]
        if let old, let index = keys.firstIndex(of: old) { keys[index] = key } else { keys.append(key) }
        var seen = Set<EditorKey>(); bindings[action] = keys.filter { seen.insert($0).inserted }
    }

    private struct ActionKey: CodingKey {
        var stringValue: String; var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: ActionKey.self)
        for action in EditorAction.allCases { if let keys = overrides[action] { try container.encode(keys, forKey: ActionKey(stringValue: action.rawValue)) } }
    }
    /// Applies stored overrides onto the current defaults. Unknown actions and fixed keys are dropped; an overridden action keeps its keys over any default that clashes.
    public init(from decoder: Decoder) throws {
        self.init()
        let container = try decoder.container(keyedBy: ActionKey.self)
        var claimed = Set<EditorKey>()
        for action in EditorAction.allCases {
            let name = ActionKey(stringValue: action.rawValue)
            guard container.contains(name), let stored = try? container.decode([EditorKey].self, forKey: name) else { continue }
            var seen = Set<EditorKey>()
            let keys = stored.filter { !isFixed($0) && !claimed.contains($0) && seen.insert($0).inserted }
            claimed.formUnion(keys); bindings[action] = keys
        }
        for action in EditorAction.allCases where !container.contains(ActionKey(stringValue: action.rawValue)) { bindings[action]?.removeAll { claimed.contains($0) } }
    }
}
