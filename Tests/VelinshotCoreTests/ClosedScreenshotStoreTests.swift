import Foundation
import XCTest
@testable import VelinshotCore

final class ClosedScreenshotStoreTests: XCTestCase {
    func testClosedScreenshotReadsBackFullResolutionWithEditsAndScale() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClosedScreenshotStore(fileURL: directory.appendingPathComponent("Support/Last closed.velinshot"))
        XCTAssertNil(try store.load())
        let image = makeImage(width: 90, height: 50) { x, y in (UInt8(x * 2), UInt8(y * 5), 40, 255) }
        var state = plainState()
        state.crop = CGRect(x: 5, y: 4, width: 60, height: 30)
        state.annotations = [Annotation(kind: .arrow, points: [CGPoint(x: 10, y: 10), CGPoint(x: 40, y: 20)])]
        let history = directory.appendingPathComponent("History", isDirectory: true)
        let entry = HistoryEntry(id: UUID(), createdAt: Date(), imageFile: "a.png", stateFile: "a.state.json", width: 90, height: 50, scale: 2)
        try store.save(image: image, screenshot: ClosedScreenshot(state: state, title: "Notes", scale: 2, historyEntry: entry, historyDirectory: history))
        let restored = try XCTUnwrap(try store.load())
        XCTAssertEqual(restored.image.width, 90)
        XCTAssertEqual(restored.image.height, 50)
        XCTAssertEqual(pixel(restored.image, 33, 21), pixel(image, 33, 21))
        XCTAssertEqual(restored.screenshot.state, state)
        XCTAssertEqual(restored.screenshot.title, "Notes")
        XCTAssertEqual(restored.screenshot.pointScale, 2)
        XCTAssertEqual(restored.screenshot.historyEntry, entry)
        XCTAssertEqual(restored.screenshot.historyDirectory, history)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.appendingPathComponent("Support").path), ["Last closed.velinshot"])
    }

    func testNewerCloseReplacesTheStoredScreenshot() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClosedScreenshotStore(fileURL: directory.appendingPathComponent("Last closed.velinshot"))
        let first = makeImage(width: 30, height: 30) { _, _ in (255, 0, 0, 255) }
        let second = makeImage(width: 20, height: 40) { _, _ in (0, 0, 255, 255) }
        try store.save(image: first, screenshot: ClosedScreenshot(state: plainState(), title: "First", scale: 2))
        try store.save(image: second, screenshot: ClosedScreenshot(state: plainState(), title: "Second", scale: 1))
        let restored = try XCTUnwrap(try store.load())
        XCTAssertEqual(restored.screenshot.title, "Second")
        XCTAssertEqual(restored.screenshot.pointScale, 1)
        XCTAssertEqual(restored.image.width, 20)
        XCTAssertEqual(pixel(restored.image, 5, 5), pixel(second, 5, 5))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["Last closed.velinshot"])
        store.clear()
        XCTAssertNil(try store.load())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).count, 0)
    }

    func testDamagedClosedScreenshotIsRejectedRatherThanOpened() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Last closed.velinshot")
        let store = ClosedScreenshotStore(fileURL: url)
        try Data("not a screenshot".utf8).write(to: url)
        XCTAssertThrowsError(try store.load())
        let image = makeImage(width: 24, height: 24) { _, _ in (10, 200, 10, 255) }
        try store.save(image: image, screenshot: ClosedScreenshot(state: plainState(), title: "Kept", scale: 1))
        let whole = try Data(contentsOf: url)
        try whole.prefix(whole.count - 40).write(to: url)
        XCTAssertThrowsError(try store.load())
        var forged = whole
        forged[9] = 0x7F
        try forged.write(to: url)
        XCTAssertThrowsError(try store.load())
        var badScale = ClosedScreenshot(state: plainState(), title: "Odd", scale: 40)
        try store.save(image: image, screenshot: badScale)
        XCTAssertEqual(try XCTUnwrap(try store.load()).screenshot.pointScale, 1)
        badScale.scale = .nan
        XCTAssertEqual(badScale.pointScale, 1)
    }
}
