import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import ZonesmithCore

/// Represents an external macOS application window controlled via the Accessibility API.
struct ManagedWindow {
    let element: AXUIElement
    let pid: pid_t
    let appName: String
    let title: String

    var trackingKey: String {
        let hash = CFHash(element)
        return "\(pid)-\(hash)"
    }
}

@MainActor
final class AccessibilityWindowEngine {
    private static let axTimeoutSeconds: Float = 0.2
    private var lastExternalPID: pid_t?
    private var preSnapFrames: [String: CGRect] = [:]
    private var workspaceObserver: NSObjectProtocol?

    init() {
        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastExternalPID = front.processIdentifier
        }

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            let pid = app.processIdentifier
            Task { @MainActor [weak self] in
                if pid != ProcessInfo.processInfo.processIdentifier {
                    self?.lastExternalPID = pid
                }
            }
        }
    }

    // MARK: - Permissions

    static func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        let options = ["AXTrustedCheckOptionPrompt" as CFString: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Window Discovery

    /// Returns the currently focused window of the frontmost external application.
    func activeExternalWindow() -> ManagedWindow? {
        guard Self.isAccessibilityTrusted() else { return nil }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        var targetApp = NSWorkspace.shared.frontmostApplication
        if targetApp?.processIdentifier == ownPID, let lastPID = lastExternalPID {
            targetApp = NSRunningApplication(processIdentifier: lastPID)
        }
        guard let app = targetApp, app.processIdentifier != ownPID else { return nil }
        return focusedWindow(for: app)
    }

    /// Live WindowServer snapshot of a top-level window (works across all apps, even unfocused).
    struct LiveWindowSnapshot {
        let windowID: CGWindowID
        let pid: pid_t
        let bounds: CGRect
    }

    /// Finds the topmost normal-layer external window containing `quartzPoint` using WindowServer.
    func topWindowSnapshot(atQuartzPoint point: CGPoint) -> LiveWindowSnapshot? {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        guard let infoList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return nil
        }

        for info in infoList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                  let windowID = info[kCGWindowNumber as String] as? CGWindowID,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.width >= 80, bounds.height >= 40,
                  bounds.contains(point) else {
                continue
            }
            return LiveWindowSnapshot(windowID: windowID, pid: pid, bounds: bounds)
        }
        return nil
    }

    /// Queries WindowServer for the live Quartz bounds of a specific `CGWindowID`.
    func liveBounds(for windowID: CGWindowID) -> CGRect? {
        guard let infoList = CGWindowListCopyWindowInfo(
            [.optionIncludingWindow],
            windowID
        ) as? [[String: Any]],
              let info = infoList.first,
              let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
              let bounds = CGRect(dictionaryRepresentation: boundsDict) else {
            return nil
        }
        return bounds
    }

    /// Resolves the `AXUIElement` window for `pid` whose frame best matches `expectedQuartzBounds`.
    func window(forPID pid: pid_t, matchingQuartzBounds expectedBounds: CGRect) -> ManagedWindow? {
        guard Self.isAccessibilityTrusted(),
              pid != ProcessInfo.processInfo.processIdentifier else {
            return nil
        }

        let appName = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "App"
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, Self.axTimeoutSeconds)

        var windowsRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
           let axWindows = windowsRef as? [AXUIElement] {
            var bestMatch: (AXUIElement, CGFloat)?
            for candidate in axWindows {
                AXUIElementSetMessagingTimeout(candidate, Self.axTimeoutSeconds)
                guard isMovableStandardWindow(candidate),
                      let candidateFrame = frame(of: candidate) else { continue }
                let delta =
                    abs(candidateFrame.origin.x - expectedBounds.origin.x) +
                    abs(candidateFrame.origin.y - expectedBounds.origin.y) +
                    abs(candidateFrame.width - expectedBounds.width) * 0.5 +
                    abs(candidateFrame.height - expectedBounds.height) * 0.5
                if bestMatch == nil || delta < bestMatch!.1 {
                    bestMatch = (candidate, delta)
                }
            }
            if let best = bestMatch, best.1 < 120 {
                let title = stringAttribute(kAXTitleAttribute, of: best.0) ?? ""
                return ManagedWindow(element: best.0, pid: pid, appName: appName, title: title)
            }
        }

        if let app = NSRunningApplication(processIdentifier: pid) {
            return focusedWindow(for: app)
        }
        return nil
    }

    /// Resolves the window currently under the given Quartz screen point (used as fallback).
    func window(atQuartzPoint point: CGPoint) -> ManagedWindow? {
        guard Self.isAccessibilityTrusted() else { return nil }

        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, Self.axTimeoutSeconds)
        var hitElement: AXUIElement?
        let result = AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hitElement)
        if result == .success, let element = hitElement {
            AXUIElementSetMessagingTimeout(element, Self.axTimeoutSeconds)
            var pid: pid_t = 0
            AXUIElementGetPid(element, &pid)
            if pid != 0 && pid != ProcessInfo.processInfo.processIdentifier {
                if let windowElement = enclosingWindow(from: element) {
                    AXUIElementSetMessagingTimeout(windowElement, Self.axTimeoutSeconds)
                    if isMovableStandardWindow(windowElement) {
                        let appName = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "App"
                        let title = stringAttribute(kAXTitleAttribute, of: windowElement) ?? ""
                        return ManagedWindow(element: windowElement, pid: pid, appName: appName, title: title)
                    }
                }
            }
        }

        // Fallback to frontmost app's focused window
        return activeExternalWindow()
    }

    func focusedWindow(for app: NSRunningApplication) -> ManagedWindow? {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, Self.axTimeoutSeconds)
        var focusedRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedRef)
        guard status == .success, let ref = focusedRef else { return nil }
        let windowElement = unsafeDowncast(ref, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(windowElement, Self.axTimeoutSeconds)
        guard isMovableStandardWindow(windowElement) else { return nil }
        let title = stringAttribute(kAXTitleAttribute, of: windowElement) ?? ""
        return ManagedWindow(
            element: windowElement,
            pid: app.processIdentifier,
            appName: app.localizedName ?? "App",
            title: title
        )
    }

    // MARK: - Window Frame Reading & Writing

    func frame(of window: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posVal = posRef, let sizeVal = sizeRef else {
            return nil
        }

        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(posVal, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeDowncast(sizeVal, to: AXValue.self), .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: origin, size: size)
    }

    /// Moves and resizes `window` to `targetQuartzFrame` (Quartz top-left coordinates).
    @discardableResult
    func setFrame(_ targetQuartzFrame: CGRect, on window: ManagedWindow, recordForUndo: Bool = true) -> Bool {
        guard Self.isAccessibilityTrusted() else { return false }

        if recordForUndo, preSnapFrames[window.trackingKey] == nil, let current = frame(of: window.element) {
            preSnapFrames[window.trackingKey] = current
        }

        let appElement = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(appElement, Self.axTimeoutSeconds)
        AXUIElementSetMessagingTimeout(window.element, Self.axTimeoutSeconds)
        let enhancedAttr = "AXEnhancedUserInterface" as CFString
        var wasEnhanced = false
        var enhancedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, enhancedAttr, &enhancedRef) == .success,
           let boolVal = enhancedRef as? Bool, boolVal {
            wasEnhanced = true
            AXUIElementSetAttributeValue(appElement, enhancedAttr, kCFBooleanFalse)
        }

        defer {
            if wasEnhanced {
                AXUIElementSetAttributeValue(appElement, enhancedAttr, kCFBooleanTrue)
            }
        }

        // Three-step position -> size -> position sequence handles multi-monitor bounds clamping cleanly.
        var origin = targetQuartzFrame.origin
        var size = targetQuartzFrame.size

        guard let posValue = AXValueCreate(.cgPoint, &origin),
              let sizeValue = AXValueCreate(.cgSize, &size) else {
            return false
        }

        let r1 = AXUIElementSetAttributeValue(window.element, kAXPositionAttribute as CFString, posValue)
        let r2 = AXUIElementSetAttributeValue(window.element, kAXSizeAttribute as CFString, sizeValue)
        let r3 = AXUIElementSetAttributeValue(window.element, kAXPositionAttribute as CFString, posValue)

        return r1 == .success || r2 == .success || r3 == .success
    }

    @discardableResult
    func restorePreviousFrame(for window: ManagedWindow) -> Bool {
        guard let previous = preSnapFrames.removeValue(forKey: window.trackingKey) else {
            return false
        }
        return setFrame(previous, on: window, recordForUndo: false)
    }

    // MARK: - Private AX Helpers

    private func enclosingWindow(from element: AXUIElement) -> AXUIElement? {
        if stringAttribute(kAXRoleAttribute, of: element) == (kAXWindowRole as String) {
            return element
        }

        var windowRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &windowRef) == .success,
           let ref = windowRef {
            return unsafeDowncast(ref, to: AXUIElement.self)
        }

        // Walk parent chain up to a reasonable depth.
        var current = element
        for _ in 0..<12 {
            var parentRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(current, kAXParentAttribute as CFString, &parentRef) == .success,
                  let ref = parentRef else {
                break
            }
            let parent = unsafeDowncast(ref, to: AXUIElement.self)
            if stringAttribute(kAXRoleAttribute, of: parent) == (kAXWindowRole as String) {
                return parent
            }
            current = parent
        }
        return nil
    }

    private func isMovableStandardWindow(_ window: AXUIElement) -> Bool {
        // Ignore full-screen windows.
        var fullScreenRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &fullScreenRef) == .success,
           let isFullScreen = fullScreenRef as? Bool, isFullScreen {
            return false
        }

        var posSettable = DarwinBoolean(false)
        AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &posSettable)
        guard posSettable.boolValue else { return false }

        if let subrole = stringAttribute(kAXSubroleAttribute, of: window) {
            // Allow standard windows and floating dialogs; exclude sheets, drawers, system dialogs.
            let excludedSubroles: Set<String> = [
                kAXSystemDialogSubrole as String,
                "AXSheet",
                "AXDrawer",
                "AXUnknown"
            ]
            if excludedSubroles.contains(subrole) {
                return false
            }
        }
        return true
    }

    private func stringAttribute(_ attribute: String, of element: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success else {
            return nil
        }
        return ref as? String
    }
}
