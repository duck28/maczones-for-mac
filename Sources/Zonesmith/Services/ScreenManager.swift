import AppKit
import CoreGraphics
import Foundation
import ZonesmithCore

/// Snapshot of a connected display with both Cocoa and Quartz coordinate frames.
struct DisplayDescriptor: Identifiable, Equatable, Sendable {
    let id: String
    let displayID: CGDirectDisplayID
    let name: String
    let frameCocoa: CGRect
    let visibleFrameCocoa: CGRect
    let frameQuartz: CGRect
    let visibleFrameQuartz: CGRect
    let isPrimary: Bool
}

@MainActor
enum ScreenManager {
    static var primaryScreenHeight: CGFloat {
        // In AppKit, NSScreen.screens[0] is always the primary display (origin (0, 0)).
        NSScreen.screens.first?.frame.height ?? 0
    }

    static func allDisplays() -> [DisplayDescriptor] {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return [] }
        let primaryHeight = primary.frame.height

        return screens.enumerated().map { index, screen in
            let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGDirectDisplayID(index)
            let stableID = stableIdentifier(for: displayID, fallbackName: screen.localizedName, index: index)
            let frameCocoa = screen.frame
            let visibleCocoa = screen.visibleFrame
            return DisplayDescriptor(
                id: stableID,
                displayID: displayID,
                name: screen.localizedName,
                frameCocoa: frameCocoa,
                visibleFrameCocoa: visibleCocoa,
                frameQuartz: ScreenCoordinates.cocoaRectToQuartz(frameCocoa, primaryScreenHeight: primaryHeight),
                visibleFrameQuartz: ScreenCoordinates.cocoaRectToQuartz(visibleCocoa, primaryScreenHeight: primaryHeight),
                isPrimary: index == 0
            )
        }
    }

    static func display(containingQuartzPoint point: CGPoint) -> DisplayDescriptor? {
        let displays = allDisplays()
        if let exact = displays.first(where: { $0.frameQuartz.contains(point) }) {
            return exact
        }
        return displays.first
    }

    static func display(forWindowQuartzFrame windowFrame: CGRect) -> DisplayDescriptor? {
        let displays = allDisplays()
        guard !displays.isEmpty else { return nil }

        var bestDisplay = displays[0]
        var bestOverlap: CGFloat = -1

        for display in displays {
            let intersection = display.frameQuartz.intersection(windowFrame)
            let area = intersection.isNull ? 0 : (intersection.width * intersection.height)
            if area > bestOverlap {
                bestOverlap = area
                bestDisplay = display
            }
        }
        return bestDisplay
    }

    private static func stableIdentifier(for displayID: CGDirectDisplayID, fallbackName: String, index: Int) -> String {
        if let uuidUnmanaged = CGDisplayCreateUUIDFromDisplayID(displayID) {
            let uuid = uuidUnmanaged.takeRetainedValue()
            if let uuidString = CFUUIDCreateString(nil, uuid) as String? {
                return uuidString
            }
        }
        return "\(fallbackName)-\(displayID)-\(index)"
    }
}
