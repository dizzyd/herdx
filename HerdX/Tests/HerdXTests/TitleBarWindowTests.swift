import AppKit
import XCTest

@testable import HerdX

/// AppKit ignores title bar clicks on a window that is not on screen, which is
/// the same silence macOS 27 gives a transparent title bar — so a window that
/// is never shown tests the part this app has to supply.
@MainActor
final class TitleBarWindowTests: XCTestCase {
    private final class RecordingWindow: TitleBarWindow {
        var actions = 0
        override func performZoom(_ sender: Any?) { actions += 1 }
        override func performMiniaturize(_ sender: Any?) { actions += 1 }
    }

    /// Pinned in the argument domain, which outranks the global one: the
    /// setting belongs to whoever's Mac this runs on.
    private var savedArguments: [String: Any] = [:]

    override func setUp() async throws {
        savedArguments = UserDefaults.standard.volatileDomain(
            forName: UserDefaults.argumentDomain)
        set(action: "Maximize")
    }

    override func tearDown() async throws {
        UserDefaults.standard.setVolatileDomain(
            savedArguments, forName: UserDefaults.argumentDomain)
    }

    private func set(action: String) {
        var pinned = savedArguments
        pinned["AppleActionOnDoubleClick"] = action
        UserDefaults.standard.setVolatileDomain(
            pinned, forName: UserDefaults.argumentDomain)
    }

    private func window() -> RecordingWindow {
        let window = RecordingWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.contentView = NSView()
        window.layoutIfNeeded()
        return window
    }

    private func click(
        _ window: NSWindow, at point: NSPoint, count: Int, between: () -> Void = {}
    ) {
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                clickCount: count, pressure: 1)!
        }
        window.sendEvent(event(.leftMouseDown))
        between()
        window.sendEvent(event(.leftMouseUp))
    }

    private func blank(_ window: NSWindow) -> NSPoint {
        NSPoint(x: 500, y: window.frame.height - 14)
    }

    func testDoubleClickOnTheTitleBarActsOnce() {
        let window = window()
        click(window, at: blank(window), count: 1)
        XCTAssertEqual(window.actions, 0)
        click(window, at: blank(window), count: 2)
        XCTAssertEqual(window.actions, 1)
        click(window, at: blank(window), count: 3)
        XCTAssertEqual(window.actions, 1)
    }

    func testDoubleClickOnTheContentDoesNothing() {
        let window = window()
        click(window, at: NSPoint(x: 500, y: 150), count: 2)
        XCTAssertEqual(window.actions, 0)
    }

    func testADragIsNotADoubleClick() {
        let window = window()
        click(window, at: blank(window), count: 2) {
            window.setFrameOrigin(NSPoint(x: 40, y: 40))
        }
        XCTAssertEqual(window.actions, 0)
    }

    /// Where AppKit does its job, doing it again would undo it.
    func testNothingIsAddedWhenAppKitAnswered() {
        final class Answering: TitleBarWindow {
            var zooms = 0
            override func zoom(_ sender: Any?) { zooms += 1 }
        }
        let window = Answering(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
            styleMask: [.titled, .resizable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        click(window, at: blank(window), count: 2) { window.performZoom(nil) }
        XCTAssertLessThanOrEqual(window.zooms, 1)
    }

    func testTheSystemSettingIsHonoured() {
        set(action: "None")
        let window = window()
        click(window, at: blank(window), count: 2)
        XCTAssertEqual(window.actions, 0)
        XCTAssertEqual(TitleBarDoubleClick.action(named: nil), .zoom)
        XCTAssertEqual(TitleBarDoubleClick.action(named: "Fill"), .zoom)
        XCTAssertEqual(TitleBarDoubleClick.action(named: "Minimize"), .minimize)
        XCTAssertEqual(TitleBarDoubleClick.action(named: "None"), .nothing)
    }
}
