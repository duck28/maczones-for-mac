import AppKit
import CoreGraphics
import Foundation
import ZonesmithCore

/// Monitors global mouse drags + modifier keys for both FancyZones (modifier drag)
/// and Magnet-style edge/corner snapping (unmodified screen-edge drag).
///
/// Designed to NEVER block the main thread:
/// - Zero `AXUIElement` calls during `leftMouseDown` or `leftMouseDragged`.
/// - Uses fast WindowServer `CGWindowListCopyWindowInfo` snapshots (throttled) to confirm window movement.
/// - Only resolves/moves the target `AXUIElement` once on `leftMouseUp` with a 0.2s AX timeout.
@MainActor
final class DragSnapController {
    private let windowEngine: AccessibilityWindowEngine
    private let overlayController: ZoneOverlayController
    private let configProvider: () -> AppConfiguration

    private var globalMonitor: Any?

    // Active drag session state
    private var isMouseDown = false
    private var trackedSnapshot: AccessibilityWindowEngine.LiveWindowSnapshot?
    private var isDraggingWindow = false
    private var lastBoundsCheckTime: CFAbsoluteTime = 0
    private var lastOverlayUpdateTime: CFAbsoluteTime = 0
    private var cachedDisplays: [DisplayDescriptor] = []
    private var pendingSnapConfirmTask: Task<Void, Never>?

    // FancyZones drag target state
    private var activeDisplay: DisplayDescriptor?
    private var anchorZoneIndex: Int?
    private var highlightedZoneIndices: [Int] = []

    // Magnet-style edge/corner snap target state
    private var pendingEdgeSnap: (display: DisplayDescriptor, action: StandardSnapAction)?

    init(
        windowEngine: AccessibilityWindowEngine,
        overlayController: ZoneOverlayController,
        configProvider: @escaping () -> AppConfiguration
    ) {
        self.windowEngine = windowEngine
        self.overlayController = overlayController
        self.configProvider = configProvider
    }

    func start() {
        guard globalMonitor == nil else { return }

        let mask: NSEvent.EventTypeMask = [
            .leftMouseDown,
            .leftMouseDragged,
            .leftMouseUp,
            .flagsChanged
        ]

        // Global event monitors deliver directly on the main thread; handling synchronously
        // avoids unbounded async Task queue pileups during 120Hz mouse drags.
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handle(eventType: event.type, modifierFlags: event.modifierFlags)
            }
        }
    }

    func stop() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        pendingSnapConfirmTask?.cancel()
        pendingSnapConfirmTask = nil
        resetDragSession(hideOverlay: true)
    }

    /// Exposed for automated runtime responsiveness tests.
    func simulateDragUpdate(quartzPoint: CGPoint, modifierFlags: NSEvent.ModifierFlags) {
        let config = configProvider()
        if cachedDisplays.isEmpty {
            cachedDisplays = ScreenManager.allDisplays()
        }
        updateOverlay(at: quartzPoint, modifierFlags: modifierFlags, config: config)
    }

    func clearSimulation() {
        resetDragSession(hideOverlay: true)
    }

    // MARK: - Event State Machine

    private func handle(eventType: NSEvent.EventType, modifierFlags: NSEvent.ModifierFlags) {
        let config = configProvider()
        guard config.dragSnapEnabled || config.edgeSnapEnabled else {
            if overlayController.isVisible {
                resetDragSession(hideOverlay: true)
            }
            return
        }

        switch eventType {
        case .leftMouseDown:
            handleMouseDown()

        case .leftMouseDragged:
            handleMouseDragged(modifierFlags: modifierFlags, config: config)

        case .flagsChanged:
            if isMouseDown && isDraggingWindow {
                updateOverlay(at: currentQuartzMouseLocation(), modifierFlags: modifierFlags, config: config)
            }

        case .leftMouseUp:
            handleMouseUp(config: config)

        default:
            break
        }
    }

    private func handleMouseDown() {
        pendingSnapConfirmTask?.cancel()
        pendingSnapConfirmTask = nil
        resetDragSession(hideOverlay: false)

        guard AccessibilityWindowEngine.isAccessibilityTrusted() else { return }
        isMouseDown = true

        // WindowServer-only snapshot: ~0.2ms, never calls AXUIElement IPC.
        let quartzPoint = currentQuartzMouseLocation()
        trackedSnapshot = windowEngine.topWindowSnapshot(atQuartzPoint: quartzPoint)
    }

    private func handleMouseDragged(modifierFlags: NSEvent.ModifierFlags, config: AppConfiguration) {
        guard isMouseDown else { return }

        let now = CFAbsoluteTimeGetCurrent()

        if !isDraggingWindow {
            guard let snapshot = trackedSnapshot else { return }
            // Throttle WindowServer bounds polling to ~30Hz until drag movement is confirmed.
            guard (now - lastBoundsCheckTime) >= 0.03 else { return }
            lastBoundsCheckTime = now

            guard let liveBounds = windowEngine.liveBounds(for: snapshot.windowID) else { return }
            let dx = liveBounds.origin.x - snapshot.bounds.origin.x
            let dy = liveBounds.origin.y - snapshot.bounds.origin.y
            guard hypot(dx, dy) >= 2.0 else { return }

            isDraggingWindow = true
            cachedDisplays = ScreenManager.allDisplays()
        }

        // Throttle overlay hit-testing to ~60Hz max.
        guard (now - lastOverlayUpdateTime) >= 0.014 else { return }
        lastOverlayUpdateTime = now

        updateOverlay(at: currentQuartzMouseLocation(), modifierFlags: modifierFlags, config: config)
    }

    private func handleMouseUp(config: AppConfiguration) {
        let wasDragging = isDraggingWindow
        let overlayVisible = overlayController.isVisible
        let wasZonesMode = overlayController.isShowingZonesOverlay
        let zoneDisplay = activeDisplay
        let zoneIndices = highlightedZoneIndices
        let edgeSnap = pendingEdgeSnap
        let snapshot = trackedSnapshot

        resetDragSession(hideOverlay: true)

        guard wasDragging, overlayVisible, AccessibilityWindowEngine.isAccessibilityTrusted() else {
            return
        }

        // Resolve the exact AXUIElement once on drop.
        let targetWindow: ManagedWindow?
        if let snapshot {
            let latestBounds = windowEngine.liveBounds(for: snapshot.windowID) ?? snapshot.bounds
            targetWindow = windowEngine.window(forPID: snapshot.pid, matchingQuartzBounds: latestBounds)
                ?? windowEngine.activeExternalWindow()
        } else {
            targetWindow = windowEngine.activeExternalWindow()
        }

        guard let window = targetWindow else { return }

        // 1. FancyZones target takes precedence when active.
        if wasZonesMode,
           let display = zoneDisplay,
           !zoneIndices.isEmpty {
            let layout = config.layout(for: display.id)
            if let combinedNormalized = ZoneGeometryEngine.combinedRect(
                for: zoneIndices,
                in: layout
            ) {
                let targetFrame = ZoneGeometryEngine.zoneRectInQuartz(
                    normalized: combinedNormalized,
                    visibleFrameQuartz: display.visibleFrameQuartz,
                    spacing: CGFloat(config.zoneSpacing),
                    outerMargin: CGFloat(config.outerMargin)
                )
                applySnappedFrame(targetFrame, to: window)
                return
            }
        }

        // 2. Magnet-style edge/corner snap target.
        if let edgeSnap {
            let targetFrame = ZoneGeometryEngine.zoneRectInQuartz(
                normalized: edgeSnap.action.normalizedRect,
                visibleFrameQuartz: edgeSnap.display.visibleFrameQuartz,
                spacing: CGFloat(config.zoneSpacing),
                outerMargin: CGFloat(config.outerMargin)
            )
            applySnappedFrame(targetFrame, to: window)
        }
    }

    private func applySnappedFrame(_ targetFrame: CGRect, to window: ManagedWindow) {
        windowEngine.setFrame(targetFrame, on: window, recordForUndo: true)
        pendingSnapConfirmTask?.cancel()
        pendingSnapConfirmTask = Task { @MainActor [weak self] in
            // Re-assert after WindowServer finishes drag commit and macOS native edge-tiling settles.
            for delayMs in [40, 160] {
                try? await Task.sleep(for: .milliseconds(delayMs))
                guard !Task.isCancelled, let self, !self.isMouseDown else { return }
                if let current = self.windowEngine.frame(of: window.element) {
                    let drift =
                        abs(current.origin.x - targetFrame.origin.x) +
                        abs(current.origin.y - targetFrame.origin.y) +
                        abs(current.width - targetFrame.width) +
                        abs(current.height - targetFrame.height)
                    if drift > 6.0 {
                        self.windowEngine.setFrame(targetFrame, on: window, recordForUndo: false)
                    }
                }
            }
        }
    }

    private func updateOverlay(at quartzPoint: CGPoint, modifierFlags: NSEvent.ModifierFlags, config: AppConfiguration) {
        if cachedDisplays.isEmpty {
            cachedDisplays = ScreenManager.allDisplays()
        }

        guard let display = cachedDisplays.first(where: { $0.frameQuartz.contains(quartzPoint) }) ?? cachedDisplays.first else {
            return
        }

        let isZoneModifierHeld = config.dragSnapEnabled &&
            isModifierPressed(config.dragActivationModifier, in: modifierFlags)

        if isZoneModifierHeld {
            pendingEdgeSnap = nil
            if !overlayController.isShowingZonesOverlay {
                overlayController.showZones(displays: cachedDisplays, config: config)
            }

            let layout = config.layout(for: display.id)
            let normPoint = ZoneGeometryEngine.normalizedPoint(
                fromQuartzPoint: quartzPoint,
                in: display.visibleFrameQuartz
            )
            guard let hoveredIndex = ZoneGeometryEngine.hitTestZone(at: normPoint, in: layout) else {
                return
            }

            if activeDisplay?.id != display.id {
                activeDisplay = display
                anchorZoneIndex = hoveredIndex
            }

            let isMultiZoneHeld = config.multiZoneModifier != config.dragActivationModifier &&
                isModifierPressed(config.multiZoneModifier, in: modifierFlags)

            let nextIndices: [Int]
            if isMultiZoneHeld {
                let anchor = anchorZoneIndex ?? hoveredIndex
                anchorZoneIndex = anchor
                nextIndices = ZoneGeometryEngine.spannedZoneIndices(
                    from: anchor,
                    to: hoveredIndex,
                    in: layout
                )
            } else {
                anchorZoneIndex = hoveredIndex
                nextIndices = [hoveredIndex]
            }

            if highlightedZoneIndices != nextIndices || activeDisplay?.id != display.id {
                highlightedZoneIndices = nextIndices
                overlayController.updateZoneHighlight(
                    displayID: display.id,
                    zoneIndices: nextIndices,
                    isMultiZone: isMultiZoneHeld
                )
            }
            return
        }

        // FancyZones modifier not held — check Magnet-style edge/corner snapping.
        activeDisplay = nil
        anchorZoneIndex = nil
        highlightedZoneIndices = []

        if config.edgeSnapEnabled,
           let action = EdgeSnapDetector.detect(
               quartzPoint: quartzPoint,
               in: display.visibleFrameQuartz,
               fullFrameQuartz: display.frameQuartz
           ) {
            if pendingEdgeSnap?.display.id != display.id || pendingEdgeSnap?.action != action || !overlayController.isVisible || overlayController.isShowingZonesOverlay {
                pendingEdgeSnap = (display, action)
                overlayController.showEdgeSnapPreview(display: display, action: action, config: config)
            }
        } else {
            pendingEdgeSnap = nil
            if overlayController.isVisible {
                overlayController.hide()
            }
        }
    }

    private func resetDragSession(hideOverlay: Bool) {
        isMouseDown = false
        trackedSnapshot = nil
        isDraggingWindow = false
        lastBoundsCheckTime = 0
        lastOverlayUpdateTime = 0
        activeDisplay = nil
        anchorZoneIndex = nil
        highlightedZoneIndices = []
        pendingEdgeSnap = nil
        cachedDisplays = []
        if hideOverlay && overlayController.isVisible {
            overlayController.hide()
        }
    }

    private func currentQuartzMouseLocation() -> CGPoint {
        ScreenCoordinates.cocoaPointToQuartz(
            NSEvent.mouseLocation,
            primaryScreenHeight: ScreenManager.primaryScreenHeight
        )
    }

    private func isModifierPressed(_ choice: ModifierChoice, in flags: NSEvent.ModifierFlags) -> Bool {
        switch choice {
        case .shift: return flags.contains(.shift)
        case .option: return flags.contains(.option)
        case .control: return flags.contains(.control)
        case .command: return flags.contains(.command)
        }
    }
}
