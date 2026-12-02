import Foundation
import XCTest
@testable import VelinshotCore

final class EditorShortcutMapTests: XCTestCase {
    func testDefaultsKeepToolLettersAndAddOneForArrowAndTwoForText() {
        let map = EditorShortcutMap()
        let letters: [(String, EditorAction)] = [("v", .select), ("d", .pen), ("a", .arrow), ("r", .rectangle), ("e", .ellipse), ("t", .text), ("h", .highlighter), ("b", .blur), ("k", .redact), ("n", .number), ("x", .crop), ("l", .line), ("c", .copy), ("s", .save)]
        for (letter, action) in letters { XCTAssertEqual(map.action(for: EditorKey(letter)), action) }
        XCTAssertEqual(map.action(for: EditorKey("1")), .arrow)
        XCTAssertEqual(map.action(for: EditorKey("2")), .text)
        XCTAssertEqual(map.keys(for: .arrow), [EditorKey("a"), EditorKey("1")])
        XCTAssertEqual(map.keys(for: .text), [EditorKey("t"), EditorKey("2")])
        XCTAssertEqual(map.action(for: EditorKey("c", modifiers: .command)), .copy)
        XCTAssertEqual(map.action(for: EditorKey("s", modifiers: .command)), .save)
        XCTAssertNil(map.action(for: EditorKey("q")))
        XCTAssertNil(map.action(for: EditorKey("a", modifiers: .option)))
    }

    func testKeysAreCaseInsensitive() {
        XCTAssertEqual(EditorKey("A"), EditorKey("a"))
        XCTAssertEqual(EditorShortcutMap().action(for: EditorKey("T")), .text)
        XCTAssertEqual(EditorKey("c", modifiers: .command).display, "⌘C")
        XCTAssertEqual(EditorKey("z", modifiers: [.command, .shift]).display, "⇧⌘Z")
        XCTAssertEqual(EditorKey.escape.display, "Esc")
    }

    func testFixedMacKeysResolveToCommandsAndNeverToActions() {
        let map = EditorShortcutMap()
        XCTAssertEqual(map.fixedCommand(for: EditorKey("z", modifiers: .command)), .undo)
        XCTAssertEqual(map.fixedCommand(for: EditorKey("z", modifiers: [.command, .shift])), .redo)
        XCTAssertEqual(map.fixedCommand(for: EditorKey("o", modifiers: .command)), .open)
        XCTAssertEqual(map.fixedCommand(for: EditorKey("v", modifiers: .command)), .paste)
        XCTAssertEqual(map.fixedCommand(for: EditorKey("=", modifiers: .command)), .zoomIn)
        XCTAssertEqual(map.fixedCommand(for: EditorKey("+", modifiers: .command)), .zoomIn)
        XCTAssertEqual(map.fixedCommand(for: EditorKey("-", modifiers: .command)), .zoomOut)
        XCTAssertEqual(map.fixedCommand(for: EditorKey("0", modifiers: .command)), .zoomToFit)
        XCTAssertEqual(map.fixedCommand(for: EditorKey("1", modifiers: .command)), .inspectorSection(0))
        XCTAssertEqual(map.fixedCommand(for: EditorKey("2", modifiers: .command)), .inspectorSection(1))
        XCTAssertEqual(map.fixedCommand(for: EditorKey("3", modifiers: .command)), .inspectorSection(2))
        XCTAssertEqual(map.fixedCommand(for: EditorKey.escape), .cancel)
        XCTAssertEqual(map.fixedCommand(for: EditorKey.delete), .deleteSelection)
        XCTAssertEqual(map.fixedCommand(for: EditorKey.forwardDelete), .deleteSelection)
        XCTAssertEqual(map.fixedCommand(for: EditorKey.tab), .nextMark)
        XCTAssertTrue(map.isFixed(EditorKey("1", modifiers: .command)))
        XCTAssertTrue(map.isFixed(EditorKey.tab))
        XCTAssertFalse(map.isFixed(EditorKey("1")))
        XCTAssertNil(map.fixedCommand(for: EditorKey("1")))
        XCTAssertNil(map.action(for: EditorKey("z", modifiers: .command)))
    }

    func testConflictNamesTheClashingActionAndIgnoresTheActionItself() {
        let map = EditorShortcutMap()
        XCTAssertEqual(map.conflict(for: EditorKey("1"), excluding: .pen), .arrow)
        XCTAssertNil(map.conflict(for: EditorKey("1"), excluding: .arrow))
        XCTAssertNil(map.conflict(for: EditorKey("q"), excluding: .pen))
    }

    func testAssignRejectsFixedKeysAndClashesWithoutChangingTheMap() {
        var map = EditorShortcutMap()
        XCTAssertThrowsError(try map.assign(EditorKey("z", modifiers: .command), to: .pen, replacing: EditorKey("d")))
        XCTAssertThrowsError(try map.assign(EditorKey("1"), to: .pen, replacing: EditorKey("d")))
        do { try map.assign(EditorKey("1"), to: .pen, replacing: EditorKey("d")) } catch let error as EditorShortcutError {
            XCTAssertEqual(error, .clash(.arrow))
        } catch { XCTAssertTrue(false) }
        do { try map.assign(EditorKey.escape, to: .pen) } catch let error as EditorShortcutError {
            XCTAssertEqual(error, .fixed)
        } catch { XCTAssertTrue(false) }
        XCTAssertEqual(map, EditorShortcutMap())
    }

    func testAssignReplacesOrAddsAKey() throws {
        var map = EditorShortcutMap()
        try map.assign(EditorKey("p"), to: .pen, replacing: EditorKey("d"))
        XCTAssertEqual(map.keys(for: .pen), [EditorKey("p")])
        XCTAssertEqual(map.action(for: EditorKey("p")), .pen)
        XCTAssertNil(map.action(for: EditorKey("d")))
        try map.assign(EditorKey("3"), to: .rectangle)
        XCTAssertEqual(map.keys(for: .rectangle), [EditorKey("r"), EditorKey("3")])
        map.remove(EditorKey("r"), from: .rectangle)
        XCTAssertEqual(map.keys(for: .rectangle), [EditorKey("3")])
    }

    func testSwapMovesTheKeyAndGivesTheOtherActionTheOldKey() {
        var map = EditorShortcutMap()
        map.swap(EditorKey("1"), to: .pen, replacing: EditorKey("d"))
        XCTAssertEqual(map.action(for: EditorKey("1")), .pen)
        XCTAssertEqual(map.action(for: EditorKey("d")), .arrow)
        XCTAssertEqual(map.keys(for: .pen), [EditorKey("1")])
        XCTAssertEqual(map.keys(for: .arrow), [EditorKey("a"), EditorKey("d")])
        map.swap(EditorKey("2"), to: .rectangle)
        XCTAssertEqual(map.keys(for: .rectangle), [EditorKey("r"), EditorKey("2")])
        XCTAssertEqual(map.keys(for: .text), [EditorKey("t")])
        map.swap(EditorKey.escape, to: .rectangle)
        XCTAssertEqual(map.keys(for: .rectangle), [EditorKey("r"), EditorKey("2")])
    }

    func testResetRestoresDefaultsForOneActionOrAll() throws {
        var map = EditorShortcutMap()
        try map.assign(EditorKey("p"), to: .pen, replacing: EditorKey("d"))
        try map.assign(EditorKey("y"), to: .line, replacing: EditorKey("l"))
        map.reset(.pen)
        XCTAssertEqual(map.keys(for: .pen), [EditorKey("d")])
        XCTAssertEqual(map.keys(for: .line), [EditorKey("y")])
        map.reset()
        XCTAssertEqual(map, EditorShortcutMap())
        XCTAssertTrue(map.overrides.isEmpty)
    }

    func testCodableStoresOnlyOverridesAndRoundTrips() throws {
        let untouched = try JSONEncoder().encode(EditorShortcutMap())
        XCTAssertEqual(String(decoding: untouched, as: UTF8.self), "{}")
        var map = EditorShortcutMap()
        try map.assign(EditorKey("p"), to: .pen, replacing: EditorKey("d"))
        try map.assign(EditorKey("s", modifiers: [.command, .shift]), to: .save)
        let data = try JSONEncoder().encode(map)
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), Set(["pen", "save"]))
        let restored = try JSONDecoder().decode(EditorShortcutMap.self, from: data)
        XCTAssertEqual(restored, map)
        XCTAssertEqual(restored.action(for: EditorKey("p")), .pen)
        XCTAssertEqual(restored.action(for: EditorKey("s", modifiers: [.command, .shift])), .save)
        XCTAssertEqual(restored.keys(for: .arrow), [EditorKey("a"), EditorKey("1")])
    }

    func testDecodingDropsUnknownActionsFixedKeysAndLetsOverridesWinClashes() throws {
        let json = #"{"pen":[{"key":"1","modifiers":0}],"teleport":[{"key":"q","modifiers":0}],"line":[{"key":"z","modifiers":1}]}"#
        let map = try JSONDecoder().decode(EditorShortcutMap.self, from: Data(json.utf8))
        XCTAssertEqual(map.action(for: EditorKey("1")), .pen)
        XCTAssertEqual(map.keys(for: .arrow), [EditorKey("a")])
        XCTAssertEqual(map.keys(for: .line), [])
        XCTAssertNil(map.action(for: EditorKey("q")))
    }
}
