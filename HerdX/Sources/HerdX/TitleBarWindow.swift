import AppKit

/// A window whose title bar answers a double-click even when it is transparent.
///
/// On macOS 27, `titlebarAppearsTransparent` costs a window this: a
/// double-click on the blank part of the title bar is taken for a window move,
/// and nothing zooms. The title text still works, and so does the same window
/// with an ordinary title bar. macOS 15 is fine either way. The transparency
/// is what carries the chrome up over the traffic lights, so it stays, and the
/// window does the zooming when AppKit has not.
class TitleBarWindow: NSWindow {
    /// Whether AppKit has answered the double-click in progress by itself.
    private var answered = false
    /// The frame when the second click went down in the title bar, or nil when
    /// there is no such click. A frame that has changed by the time it comes
    /// up means the window was dragged or resized instead.
    private var pressedFrame: NSRect?

    override func performZoom(_ sender: Any?) {
        answered = true
        super.performZoom(sender)
    }

    override func performMiniaturize(_ sender: Any?) {
        answered = true
        super.performMiniaturize(sender)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            answered = false
            pressedFrame =
                event.clickCount == 2 && isBlankTitleBar(event.locationInWindow) ? frame : nil
        }
        super.sendEvent(event)

        guard event.type == .leftMouseUp, let pressed = pressedFrame else { return }
        pressedFrame = nil
        guard event.clickCount == 2, !answered, frame == pressed,
            isBlankTitleBar(event.locationInWindow)
        else { return }
        switch TitleBarDoubleClick.preferred() {
        case .zoom: performZoom(nil)
        case .minimize: performMiniaturize(nil)
        case .nothing: break
        }
    }

    /// In the title bar and not on one of the traffic lights.
    private func isBlankTitleBar(_ point: NSPoint) -> Bool {
        guard !styleMask.contains(.fullScreen), point.y >= contentLayoutRect.maxY,
            let hit = contentView?.superview?.hitTest(point)
        else { return false }
        return !(hit is NSButton)
    }
}

/// What System Settings says double-clicking a title bar should do.
///
/// AppKit has no public way to ask it, so anything standing in for AppKit has
/// to read the setting itself.
enum TitleBarDoubleClick {
    case zoom, minimize, nothing

    static func preferred(in defaults: UserDefaults = .standard) -> TitleBarDoubleClick {
        action(named: defaults.string(forKey: "AppleActionOnDoubleClick"))
    }

    /// Unset means zoom, which is the system's default. So does "Fill", which
    /// has no public API; zoom is the nearest thing to it.
    static func action(named name: String?) -> TitleBarDoubleClick {
        switch name {
        case "Minimize": return .minimize
        case "None": return .nothing
        default: return .zoom
        }
    }
}
