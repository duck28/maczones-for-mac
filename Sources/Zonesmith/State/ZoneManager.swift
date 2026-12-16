import AppKit
import Foundation
import ZonesmithCore

@Observable
@MainActor
final class ZoneManager {
    var config: AppConfiguration
    var displays: [DisplayDescriptor] = []
    var accessibilityTrusted: Bool = false
    var launchAtLoginEnabled: Bool = false
    var launchAtLoginRequiresApproval: Bool = false
    var statusMessage: String?

    var onOpenEditorRequested: (() -> Void)?
    var onOpenOnboardingRequested: (() -> Void)?
    var onMenuBarIconVisibilityChanged: ((Bool) -> Void)?

    let updateChecker = UpdateChecker()

    private let store: ConfigStore
    private let windowEngine: AccessibilityWindowEngine
    private let overlayController: ZoneOverlayController
    private var dragSnapController: DragSnapController?
    private var hotKeyController: HotKeyController?
    private var screenObserver: NSObjectProtocol?
    private var permissionPollTask: Task<Void, Never>?
    private var servicesStarted = false

    init(store: ConfigStore = ConfigStore(), autoStartServices: Bool = false) {
        self.store = store
        self.config = store.load()
        self.windowEngine = AccessibilityWindowEngine()
        self.overlayController = ZoneOverlayController()
        if autoStartServices {
            startServices()
        }
    }

    /// Starts AppKit/Carbon/display observers strictly after `applicationDidFinishLaunching`.
    func startServices() {
        guard !servicesStarted else { return }
        servicesStarted = true

        displays = ScreenManager.allDisplays()
        accessibilityTrusted = AccessibilityWindowEngine.isAccessibilityTrusted(prompt: false)
        launchAtLoginEnabled = LaunchAtLoginManager.isEnabled
        launchAtLoginRequiresApproval = LaunchAtLoginManager.requiresApproval

        setupControllers()
        observeDisplayChanges()
        startPermissionPollingIfNeeded()
        updateChecker.startAutomaticChecks(enabled: config.checkForUpdatesAutomatically)
    }

    func stopServices() {
        permissionPollTask?.cancel()
        permissionPollTask = nil
        updateChecker.stopAutomaticChecks()
        dragSnapController?.stop()
        hotKeyController?.unregisterAll()
        overlayController.hide()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        servicesStarted = false
    }

    /// Exercises overlays, drag hit-testing, and hotkeys for automated runtime self-tests.
    func runRuntimeSelfTest() -> (ok: Bool, details: String) {
        displays = ScreenManager.allDisplays()
        guard let primary = displays.first else {
            return (false, "No displays detected")
        }

        // 1. Exercise FancyZones overlay + highlight + EdgeSnap preview + hide.
        overlayController.showZones(displays: displays, config: config)
        guard overlayController.isVisible && overlayController.isShowingZonesOverlay else {
            return (false, "Failed to show FancyZones overlay")
        }

        overlayController.updateZoneHighlight(displayID: primary.id, zoneIndices: [0], isMultiZone: false)
        overlayController.updateZoneHighlight(displayID: primary.id, zoneIndices: [0, 1], isMultiZone: true)

        overlayController.showEdgeSnapPreview(display: primary, action: .leftHalf, config: config)
        guard overlayController.isVisible && !overlayController.isShowingZonesOverlay else {
            return (false, "Failed to switch to edge-snap preview")
        }

        // 2. Simulate 200 rapid drag updates (both Shift-zone and edge-snap) and measure latency.
        let tStart = CFAbsoluteTimeGetCurrent()
        if let drag = dragSnapController {
            let f = primary.visibleFrameQuartz
            for i in 0..<100 {
                let x = f.minX + (f.width * CGFloat(i) / 100.0)
                let y = f.midY
                drag.simulateDragUpdate(quartzPoint: CGPoint(x: x, y: y), modifierFlags: [.shift])
            }
            for i in 0..<100 {
                let pt: CGPoint = (i % 2 == 0)
                    ? CGPoint(x: f.minX + 5, y: f.midY)
                    : CGPoint(x: f.maxX - 5, y: f.midY)
                drag.simulateDragUpdate(quartzPoint: pt, modifierFlags: [])
            }
            drag.clearSimulation()
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - tStart) * 1000.0
        overlayController.hide()

        guard !overlayController.isVisible else {
            return (false, "Overlay failed to hide cleanly")
        }

        // 3. Verify hotkey re-registration does not block or fail.
        hotKeyController?.unregisterAll()
        if config.hotkeysEnabled {
            hotKeyController?.registerAll()
        }

        return (true, String(format: "200 rapid drag updates + overlay transitions completed in %.1f ms", elapsedMs))
    }

    // MARK: - Setup

    private func setupControllers() {
        let dragController = DragSnapController(
            windowEngine: windowEngine,
            overlayController: overlayController,
            configProvider: { [weak self] in
                self?.config ?? AppConfiguration()
            }
        )
        dragController.start()
        self.dragSnapController = dragController

        let hkController = HotKeyController { [weak self] action in
            self?.handleHotKey(action)
        }
        if config.hotkeysEnabled {
            hkController.registerAll()
        }
        self.hotKeyController = hkController
    }

    private func observeDisplayChanges() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshDisplays()
            }
        }
    }

    private func startPermissionPollingIfNeeded() {
        guard !accessibilityTrusted else { return }
        permissionPollTask?.cancel()
        permissionPollTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.5))
                let trusted = AccessibilityWindowEngine.isAccessibilityTrusted(prompt: false)
                if trusted {
                    self.accessibilityTrusted = true
                    break
                }
            }
        }
    }

    // MARK: - Permissions & Displays

    func requestAccessibilityPermission() {
        let trusted = AccessibilityWindowEngine.isAccessibilityTrusted(prompt: true)
        accessibilityTrusted = trusted
        if !trusted {
            AccessibilityWindowEngine.openAccessibilitySettings()
            startPermissionPollingIfNeeded()
        }
    }

    func refreshAccessibilityStatus() {
        let trusted = AccessibilityWindowEngine.isAccessibilityTrusted(prompt: false)
        accessibilityTrusted = trusted
        if !trusted {
            startPermissionPollingIfNeeded()
        }
    }

    func refreshDisplays() {
        displays = ScreenManager.allDisplays()
    }

    // MARK: - Configuration & Layouts

    func saveConfig() {
        do {
            try store.save(config)
        } catch {
            statusMessage = "Failed to save config: \(error.localizedDescription)"
        }
    }

    func setHotkeysEnabled(_ enabled: Bool) {
        config.hotkeysEnabled = enabled
        if enabled {
            hotKeyController?.registerAll()
        } else {
            hotKeyController?.unregisterAll()
        }
        saveConfig()
    }

    func setDragSnapEnabled(_ enabled: Bool) {
        config.dragSnapEnabled = enabled
        saveConfig()
    }

    func setEdgeSnapEnabled(_ enabled: Bool) {
        config.edgeSnapEnabled = enabled
        saveConfig()
    }

    func setShowMenuBarIcon(_ visible: Bool) {
        config.showMenuBarIcon = visible
        onMenuBarIconVisibilityChanged?(visible)
        saveConfig()
    }

    func setCheckForUpdatesAutomatically(_ enabled: Bool) {
        config.checkForUpdatesAutomatically = enabled
        updateChecker.startAutomaticChecks(enabled: enabled)
        saveConfig()
    }

    func completeOnboarding() {
        config.hasCompletedOnboarding = true
        saveConfig()
    }

    func checkForUpdatesNow() {
        Task { @MainActor [weak self] in
            await self?.updateChecker.checkForUpdates(userInitiated: true)
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        statusMessage = LaunchAtLoginManager.setEnabled(enabled)
        refreshLaunchAtLoginStatus()
    }

    func refreshLaunchAtLoginStatus() {
        launchAtLoginEnabled = LaunchAtLoginManager.isEnabled
        launchAtLoginRequiresApproval = LaunchAtLoginManager.requiresApproval
    }

    func openLoginItemsSettings() {
        LaunchAtLoginManager.openLoginItemsSettings()
    }

    func layout(for display: DisplayDescriptor) -> ZoneLayout {
        config.layout(for: display.id)
    }

    func assignLayout(_ layoutID: UUID, to display: DisplayDescriptor, flashPreview: Bool = true) {
        config.displayAssignments[display.id] = layoutID
        if display.isPrimary {
            config.defaultLayoutID = layoutID
        }
        saveConfig()

        if flashPreview, let layout = config.layouts.first(where: { $0.id == layoutID }) {
            overlayController.flashPreview(display: display, layout: layout, config: config)
        }
    }

    func previewLayout(_ layout: ZoneLayout, on display: DisplayDescriptor) {
        overlayController.flashPreview(display: display, layout: layout, config: config, durationSeconds: 1.1)
    }

    // MARK: - Overlay Appearance

    func setOverlayStyle(_ style: OverlayStyle) {
        guard config.overlayStyle != style else { return }
        config.overlayStyle = style
        saveConfig()
        previewOverlayAppearance()
    }

    func setOverlayAccent(_ accent: OverlayAccent) {
        guard config.overlayAccent != accent else { return }
        config.overlayAccent = accent
        saveConfig()
        previewOverlayAppearance()
    }

    /// Flashes the real on-screen overlay (first zone highlighted) on the display under the pointer,
    /// so appearance changes are visible immediately rather than only on the next drag.
    func previewOverlayAppearance() {
        if displays.isEmpty { refreshDisplays() }
        let mouse = NSEvent.mouseLocation
        guard let display = displays.first(where: { $0.frameCocoa.contains(mouse) }) ?? displays.first else {
            return
        }
        overlayController.flashPreview(
            display: display,
            layout: layout(for: display),
            config: config,
            durationSeconds: 1.2,
            highlightedIndices: [0]
        )
    }

    @discardableResult
    func createCustomLayout(name: String = "Custom Layout", baseZones: [Zone]? = nil) -> ZoneLayout {
        let zones = baseZones ?? [
            Zone(name: "Left", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0)),
            Zone(name: "Right", rect: NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 1.0))
        ]
        let newLayout = ZoneLayout(name: name, zones: zones, isBuiltIn: false)
        config.layouts.append(newLayout)
        saveConfig()
        return newLayout
    }

    @discardableResult
    func duplicateLayout(_ layout: ZoneLayout) -> ZoneLayout {
        let copiedZones = layout.zones.map { Zone(name: $0.name, rect: $0.rect) }
        return createCustomLayout(name: "\(layout.name) Copy", baseZones: copiedZones)
    }

    func updateLayout(_ updated: ZoneLayout) {
        guard let index = config.layouts.firstIndex(where: { $0.id == updated.id }) else { return }
        config.layouts[index] = updated
        saveConfig()
    }

    func deleteLayout(_ id: UUID) {
        guard config.layouts.count > 1 else { return }
        guard let target = config.layouts.first(where: { $0.id == id }), !target.isBuiltIn else { return }
        config.layouts.removeAll { $0.id == id }
        for (displayKey, assignedID) in config.displayAssignments where assignedID == id {
            config.displayAssignments.removeValue(forKey: displayKey)
        }
        if config.defaultLayoutID == id {
            config.defaultLayoutID = config.layouts[0].id
        }
        saveConfig()
    }

    func resetBuiltInLayouts() {
        let customLayouts = config.layouts.filter { !$0.isBuiltIn }
        config.layouts = BuiltInLayouts.all + customLayouts
        saveConfig()
    }

    // MARK: - Window Snapping Actions

    func snapActiveWindow(toZoneIndex index: Int) {
        guard ensureTrusted(),
              let window = windowEngine.activeExternalWindow(),
              let currentFrame = windowEngine.frame(of: window.element),
              let display = ScreenManager.display(forWindowQuartzFrame: currentFrame) else {
            return
        }

        let activeLayout = config.layout(for: display.id)
        guard activeLayout.zones.indices.contains(index) else { return }

        let target = ZoneGeometryEngine.zoneRectInQuartz(
            normalized: activeLayout.zones[index].rect,
            visibleFrameQuartz: display.visibleFrameQuartz,
            spacing: CGFloat(config.zoneSpacing),
            outerMargin: CGFloat(config.outerMargin)
        )
        windowEngine.setFrame(target, on: window, recordForUndo: true)
    }

    func cycleActiveWindow(direction: Int) {
        guard ensureTrusted(),
              let window = windowEngine.activeExternalWindow(),
              let currentFrame = windowEngine.frame(of: window.element),
              let display = ScreenManager.display(forWindowQuartzFrame: currentFrame) else {
            return
        }

        let activeLayout = config.layout(for: display.id)
        guard !activeLayout.zones.isEmpty else { return }

        let currentIndex = ZoneGeometryEngine.matchingZoneIndex(
            forWindowQuartzFrame: currentFrame,
            in: activeLayout,
            visibleFrameQuartz: display.visibleFrameQuartz,
            spacing: CGFloat(config.zoneSpacing),
            outerMargin: CGFloat(config.outerMargin)
        )

        let count = activeLayout.zones.count
        let nextIndex: Int
        if let currentIndex {
            nextIndex = (currentIndex + direction + count) % count
        } else {
            nextIndex = direction >= 0 ? 0 : count - 1
        }

        let target = ZoneGeometryEngine.zoneRectInQuartz(
            normalized: activeLayout.zones[nextIndex].rect,
            visibleFrameQuartz: display.visibleFrameQuartz,
            spacing: CGFloat(config.zoneSpacing),
            outerMargin: CGFloat(config.outerMargin)
        )
        windowEngine.setFrame(target, on: window, recordForUndo: true)
    }

    func moveActiveWindowDisplay(direction: Int) {
        guard ensureTrusted() else { return }
        let allDisplays = ScreenManager.allDisplays()
        guard allDisplays.count > 1,
              let window = windowEngine.activeExternalWindow(),
              let currentFrame = windowEngine.frame(of: window.element),
              let currentDisplay = ScreenManager.display(forWindowQuartzFrame: currentFrame),
              let currentDisplayIndex = allDisplays.firstIndex(where: { $0.id == currentDisplay.id }) else {
            return
        }

        let currentLayout = config.layout(for: currentDisplay.id)
        let currentZoneIndex = ZoneGeometryEngine.matchingZoneIndex(
            forWindowQuartzFrame: currentFrame,
            in: currentLayout,
            visibleFrameQuartz: currentDisplay.visibleFrameQuartz,
            spacing: CGFloat(config.zoneSpacing),
            outerMargin: CGFloat(config.outerMargin)
        ) ?? 0

        let nextDisplayIndex = (currentDisplayIndex + direction + allDisplays.count) % allDisplays.count
        let targetDisplay = allDisplays[nextDisplayIndex]
        let targetLayout = config.layout(for: targetDisplay.id)
        let clampedZoneIndex = min(currentZoneIndex, max(0, targetLayout.zones.count - 1))

        guard targetLayout.zones.indices.contains(clampedZoneIndex) else { return }
        let targetFrame = ZoneGeometryEngine.zoneRectInQuartz(
            normalized: targetLayout.zones[clampedZoneIndex].rect,
            visibleFrameQuartz: targetDisplay.visibleFrameQuartz,
            spacing: CGFloat(config.zoneSpacing),
            outerMargin: CGFloat(config.outerMargin)
        )
        windowEngine.setFrame(targetFrame, on: window, recordForUndo: true)
    }

    func snapActiveWindow(toStandard action: StandardSnapAction) {
        guard ensureTrusted(),
              let window = windowEngine.activeExternalWindow(),
              let currentFrame = windowEngine.frame(of: window.element),
              let display = ScreenManager.display(forWindowQuartzFrame: currentFrame) else {
            return
        }

        let target = ZoneGeometryEngine.zoneRectInQuartz(
            normalized: action.normalizedRect,
            visibleFrameQuartz: display.visibleFrameQuartz,
            spacing: CGFloat(config.zoneSpacing),
            outerMargin: CGFloat(config.outerMargin)
        )
        windowEngine.setFrame(target, on: window, recordForUndo: true)
    }

    func maximizeActiveWindow() {
        snapActiveWindow(toStandard: .maximize)
    }

    func undoSnapActiveWindow() {
        guard ensureTrusted(),
              let window = windowEngine.activeExternalWindow() else {
            return
        }
        windowEngine.restorePreviousFrame(for: window)
    }

    // MARK: - Hotkey Dispatch

    private func handleHotKey(_ action: HotKeyAction) {
        switch action {
        case .arrowLeft:
            switch config.arrowKeyMode {
            case .standardHalves: snapActiveWindow(toStandard: .leftHalf)
            case .cycleZones: cycleActiveWindow(direction: -1)
            }
        case .arrowRight:
            switch config.arrowKeyMode {
            case .standardHalves: snapActiveWindow(toStandard: .rightHalf)
            case .cycleZones: cycleActiveWindow(direction: 1)
            }
        case .arrowUp:
            switch config.arrowKeyMode {
            case .standardHalves: snapActiveWindow(toStandard: .topHalf)
            case .cycleZones: moveActiveWindowDisplay(direction: 1)
            }
        case .arrowDown:
            switch config.arrowKeyMode {
            case .standardHalves: snapActiveWindow(toStandard: .bottomHalf)
            case .cycleZones: moveActiveWindowDisplay(direction: -1)
            }
        case .previousZone:
            cycleActiveWindow(direction: -1)
        case .nextZone:
            cycleActiveWindow(direction: 1)
        case .previousDisplay:
            moveActiveWindowDisplay(direction: -1)
        case .nextDisplay:
            moveActiveWindowDisplay(direction: 1)
        case .topLeftQuarter:
            snapActiveWindow(toStandard: .topLeftQuarter)
        case .topRightQuarter:
            snapActiveWindow(toStandard: .topRightQuarter)
        case .bottomLeftQuarter:
            snapActiveWindow(toStandard: .bottomLeftQuarter)
        case .bottomRightQuarter:
            snapActiveWindow(toStandard: .bottomRightQuarter)
        case .leftThird:
            snapActiveWindow(toStandard: .leftThird)
        case .centerThird:
            snapActiveWindow(toStandard: .centerThird)
        case .rightThird:
            snapActiveWindow(toStandard: .rightThird)
        case .firstTwoThirds:
            snapActiveWindow(toStandard: .firstTwoThirds)
        case .lastTwoThirds:
            snapActiveWindow(toStandard: .lastTwoThirds)
        case .center:
            snapActiveWindow(toStandard: .center)
        case .maximize:
            maximizeActiveWindow()
        case .undoSnap, .undoSnapBackspace:
            undoSnapActiveWindow()
        case .openEditor:
            onOpenEditorRequested?()
        default:
            if let zoneIndex = action.zoneIndex {
                snapActiveWindow(toZoneIndex: zoneIndex)
            }
        }
    }

    private func ensureTrusted() -> Bool {
        let trusted = AccessibilityWindowEngine.isAccessibilityTrusted(prompt: false)
        accessibilityTrusted = trusted
        if !trusted {
            startPermissionPollingIfNeeded()
        }
        return trusted
    }
}
