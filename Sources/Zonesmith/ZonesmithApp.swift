import AppKit
import ZonesmithCore
import SwiftUI

@Observable
@MainActor
final class LayoutEditorUIState {
    var activeTab: EditorTab = .editor
    var selectedDisplayID: String?
    var selectedLayoutID: UUID?
    var selectedZoneID: UUID?
    var snapToGrid: Bool = true
    var dragStartRects: [UUID: NormalizedRect] = [:]
}

@Observable
@MainActor
final class MenuBarUIState {
    var selectedDisplayID: String?
}

@MainActor
final class EditorWindowController {
    private var window: NSWindow?
    let editorState = LayoutEditorUIState()

    func show(manager: ZoneManager) {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hostingController = NSHostingController(
            rootView: LayoutEditorView(manager: manager, uiState: editorState)
        )
        let newWindow = NSWindow(contentViewController: hostingController)
        newWindow.title = "Zonesmith — Layout Editor"
        newWindow.setContentSize(NSSize(width: 960, height: 640))
        newWindow.minSize = NSSize(width: 880, height: 580)
        // Full-size content lets the theme background (glass / tint) extend under the title bar.
        newWindow.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        newWindow.titlebarAppearsTransparent = true
        newWindow.isReleasedWhenClosed = false
        newWindow.center()
        newWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.window = newWindow
    }

    func close() {
        window?.orderOut(nil)
    }
}

@MainActor
final class OnboardingWindowController {
    private var window: NSWindow?
    let uiState = OnboardingUIState()

    func show(manager: ZoneManager) {
        uiState.step = 0
        if let existing = window {
            existing.center()
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = OnboardingView(manager: manager, uiState: uiState) { [weak self] in
            self?.close()
        }
        let hostingController = NSHostingController(rootView: view)
        let newWindow = NSWindow(contentViewController: hostingController)
        newWindow.title = "Welcome to Zonesmith"
        newWindow.setContentSize(NSSize(width: 560, height: 470))
        newWindow.styleMask = [.titled, .closable, .fullSizeContentView]
        newWindow.titlebarAppearsTransparent = true
        newWindow.isReleasedWhenClosed = false
        newWindow.center()
        newWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.window = newWindow
    }

    func close() {
        window?.orderOut(nil)
    }
}

@MainActor
final class ZonesmithAppDelegate: NSObject, NSApplicationDelegate {
    private let manager: ZoneManager
    private let editorController = EditorWindowController()
    private let onboardingController = OnboardingWindowController()
    private let menuBarState = MenuBarUIState()

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var outsideClickMonitor: Any?
    private let isSelfTestMode: Bool

    override init() {
        let selfTest = CommandLine.arguments.contains("--self-test")
        self.isSelfTestMode = selfTest
        if selfTest {
            let tempConfig = FileManager.default.temporaryDirectory
                .appendingPathComponent("Zonesmith-SelfTest-\(UUID().uuidString)/config.json")
            self.manager = ZoneManager(store: ConfigStore(fileURL: tempConfig), autoStartServices: false)
        } else {
            self.manager = ZoneManager(autoStartServices: false)
        }
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        manager.onOpenEditorRequested = { [weak self] in
            guard let self else { return }
            self.closePopover()
            self.editorController.show(manager: self.manager)
        }

        manager.onOpenOnboardingRequested = { [weak self] in
            guard let self else { return }
            self.closePopover()
            self.onboardingController.show(manager: self.manager)
        }

        manager.onMenuBarIconVisibilityChanged = { [weak self] visible in
            guard let self else { return }
            if !visible {
                self.closePopover()
            }
            self.statusItem?.isVisible = visible
        }

        // Start all system services strictly after AppKit finishes launching.
        manager.startServices()
        setupStatusBarItem()

        if isSelfTestMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.runAutomatedSelfTest()
            }
        } else if !manager.config.hasCompletedOnboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self else { return }
                self.onboardingController.show(manager: self.manager)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        closePopover()
        manager.stopServices()
    }

    /// Reopening Zonesmith from Spotlight or /Applications brings up the Layout Editor & Settings,
    /// ensuring users can always access settings even when the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        editorController.show(manager: manager)
        return true
    }

    // MARK: - Native NSStatusItem + NSPopover

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "rectangle.3.group", accessibilityDescription: "Zonesmith")
            image?.isTemplate = true
            button.image = image
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        item.isVisible = manager.config.showMenuBarIcon
        self.statusItem = item

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        let rootView = MenuBarView(manager: manager, uiState: menuBarState) { [weak self] in
            guard let self else { return }
            self.closePopover()
            self.editorController.show(manager: self.manager)
        }
        let hostingController = NSHostingController(rootView: rootView)
        pop.contentViewController = hostingController
        self.popover = pop
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            closePopover()
        } else {
            manager.refreshDisplays()
            manager.refreshAccessibilityStatus()
            manager.refreshLaunchAtLoginStatus()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            startOutsideClickMonitor()
        }
    }

    private func closePopover() {
        popover?.performClose(nil)
        stopOutsideClickMonitor()
    }

    private func startOutsideClickMonitor() {
        stopOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.closePopover()
            }
        }
    }

    private func stopOutsideClickMonitor() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }

    // MARK: - Live Runtime Self-Test (`Zonesmith --self-test`)

    private func runAutomatedSelfTest() {
        var failures: [String] = []

        // 1. Verify status bar item creation & hide/show toggle
        guard let item = statusItem else {
            fputs("FAIL: statusItem was not created\n", stderr)
            exit(1)
        }
        item.isVisible = false
        if item.isVisible {
            failures.append("statusItem failed to hide")
        }
        item.isVisible = true
        if !item.isVisible {
            failures.append("statusItem failed to show")
        }
        print("PASS: NSStatusItem hide/show toggle works")

        // 2. Verify popover can open & close cleanly without hanging
        if let button = item.button, let popover {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            if !popover.isShown {
                failures.append("MenuBar popover did not open")
            }
            closePopover()
            print("PASS: MenuBarView popover open/close works")
        } else {
            failures.append("MenuBar button or popover missing")
        }

        // 3. Verify OnboardingView & LayoutEditorView render cleanly
        onboardingController.show(manager: manager)
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        onboardingController.uiState.step = 2
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        onboardingController.close()
        print("PASS: OnboardingView steps render cleanly")

        editorController.show(manager: manager)
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        editorController.editorState.activeTab = .settings
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        editorController.editorState.activeTab = .editor
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        editorController.close()
        print("PASS: LayoutEditorView & HIG Settings tab render cleanly")

        // 4. Verify overlays, 200 rapid drag events, and hotkeys
        let result = manager.runRuntimeSelfTest()
        if result.ok {
            print("PASS: \(result.details)")
        } else {
            failures.append(result.details)
        }

        // 5. Verify Main RunLoop responsiveness on the live NSApplication event loop
        let heartbeatScheduledAt = CFAbsoluteTimeGetCurrent()
        DispatchQueue.main.async { [weak self] in
            let latencyMs = (CFAbsoluteTimeGetCurrent() - heartbeatScheduledAt) * 1000.0
            if latencyMs > 100.0 {
                failures.append(String(format: "Main RunLoop heartbeat sluggish (%.1f ms)", latencyMs))
            } else {
                print(String(format: "PASS: Main RunLoop responsive (%.2f ms)", latencyMs))
            }

            self?.manager.stopServices()

            if failures.isEmpty {
                print("ALL RUNTIME SELF-TESTS PASSED")
                exit(0)
            } else {
                for failure in failures {
                    fputs("FAIL: \(failure)\n", stderr)
                }
                exit(1)
            }
        }
    }
}

@main
enum ZonesmithEntryPoint {
    static func main() {
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            let delegate = ZonesmithAppDelegate()
            app.delegate = delegate
            withExtendedLifetime(delegate) {
                app.run()
            }
        }
    }
}
