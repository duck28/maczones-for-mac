import ZonesmithCore
import SwiftUI

enum EditorTab: String, CaseIterable, Identifiable {
    case editor = "Layout Editor"
    case settings = "Settings & Shortcuts"

    var id: String { rawValue }
}

struct LayoutEditorView: View {
    @Bindable var manager: ZoneManager
    @Bindable var uiState: LayoutEditorUIState

    private var selectedDisplay: DisplayDescriptor? {
        if let id = uiState.selectedDisplayID,
           let match = manager.displays.first(where: { $0.id == id }) {
            return match
        }
        return manager.displays.first
    }

    private var selectedLayout: ZoneLayout? {
        if let id = uiState.selectedLayoutID,
           let match = manager.config.layouts.first(where: { $0.id == id }) {
            return match
        }
        if let display = selectedDisplay {
            return manager.layout(for: display)
        }
        return manager.config.layouts.first
    }

    private var themeAccent: Color { manager.config.overlayAccent.swiftUIColor }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()

            switch uiState.activeTab {
            case .editor:
                editorWorkspace
            case .settings:
                settingsView
            }
        }
        .frame(minWidth: 880, minHeight: 580)
        .appTheme(manager.config)
        .onAppear {
            manager.refreshDisplays()
            manager.refreshAccessibilityStatus()
            manager.refreshLaunchAtLoginStatus()
            if uiState.selectedDisplayID == nil {
                uiState.selectedDisplayID = manager.displays.first?.id
            }
            if uiState.selectedLayoutID == nil, let display = selectedDisplay {
                uiState.selectedLayoutID = manager.layout(for: display).id
            }
        }
    }

    private var topBar: some View {
        HStack {
            HStack(spacing: 8) {
                AppIconBadgeView(size: 26)
                Text("Zonesmith")
                    .font(.title3.weight(.semibold))
            }

            Spacer()

            Picker("", selection: $uiState.activeTab) {
                ForEach(EditorTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 320)

            Spacer()

            if !manager.accessibilityTrusted {
                Button {
                    manager.requestAccessibilityPermission()
                } label: {
                    Label("Grant Accessibility", systemImage: "exclamationmark.triangle.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.small)
            } else {
                Label("Ready", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: - Editor Workspace

    private var editorWorkspace: some View {
        HSplitView {
            sidebar
                .frame(minWidth: 240, idealWidth: 260, maxWidth: 300)

            if let layout = selectedLayout {
                canvasArea(for: layout)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("No Layout Selected", systemImage: "rectangle.3.group")
            }
        }
    }

    private var sidebar: some View {
        List {
            Section("Displays") {
                ForEach(manager.displays) { display in
                    let assigned = manager.layout(for: display)
                    let isSelected = display.id == selectedDisplay?.id
                    Button {
                        uiState.selectedDisplayID = display.id
                        uiState.selectedLayoutID = assigned.id
                        uiState.selectedZoneID = nil
                    } label: {
                        HStack {
                            Image(systemName: "display")
                                .foregroundStyle(isSelected ? themeAccent : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(display.isPrimary ? "\(display.name) (Main)" : display.name)
                                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                Text("\(Int(display.frameCocoa.width))×\(Int(display.frameCocoa.height)) • \(assigned.name)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                }
            }

            Section {
                ForEach(manager.config.layouts) { layout in
                    let isSelected = layout.id == selectedLayout?.id
                    let isAssigned = selectedDisplay.map { manager.layout(for: $0).id == layout.id } ?? false

                    HStack(spacing: 10) {
                        LayoutThumbnailView(layout: layout, isSelected: isSelected, showNumbers: false)
                            .frame(width: 48, height: 32)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(layout.name)
                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                .lineLimit(1)
                            HStack(spacing: 4) {
                                Text("\(layout.zones.count) zones")
                                if isAssigned {
                                    Text("• Active")
                                        .foregroundStyle(themeAccent)
                                }
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        uiState.selectedLayoutID = layout.id
                        uiState.selectedZoneID = layout.zones.first?.id
                    }
                    .listRowBackground(isSelected ? themeAccent.opacity(0.14) : Color.clear)
                    .contextMenu {
                        if let display = selectedDisplay {
                            Button("Assign to \(display.name)") {
                                manager.assignLayout(layout.id, to: display, flashPreview: true)
                            }
                        }
                        Button("Duplicate Layout") {
                            let copy = manager.duplicateLayout(layout)
                            uiState.selectedLayoutID = copy.id
                            uiState.selectedZoneID = copy.zones.first?.id
                        }
                        if !layout.isBuiltIn {
                            Divider()
                            Button("Delete Layout", role: .destructive) {
                                manager.deleteLayout(layout.id)
                                uiState.selectedLayoutID = manager.config.layouts.first?.id
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Layouts")
                    Spacer()
                    Button {
                        let custom = manager.createCustomLayout(name: "Custom \(manager.config.layouts.count + 1)")
                        uiState.selectedLayoutID = custom.id
                        uiState.selectedZoneID = custom.zones.first?.id
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.borderless)
                    .help("Create New Custom Layout")
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func canvasArea(for layout: ZoneLayout) -> some View {
        let isAssignedToCurrent = selectedDisplay.map { manager.layout(for: $0).id == layout.id } ?? false

        return VStack(spacing: 12) {
            // Layout action bar
            HStack(spacing: 10) {
                if layout.isBuiltIn {
                    Text(layout.name)
                        .font(.title3.weight(.semibold))
                    Text("Built-in")
                        .font(.caption)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.secondary.opacity(0.16)))
                } else {
                    TextField("Layout Name", text: Binding(
                        get: { layout.name },
                        set: { newName in
                            var updated = layout
                            updated.name = newName
                            manager.updateLayout(updated)
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                }

                Spacer()

                if let display = selectedDisplay {
                    Button {
                        manager.previewLayout(layout, on: display)
                    } label: {
                        Label("Preview", systemImage: "eye")
                    }
                    .controlSize(.small)

                    Button {
                        manager.assignLayout(layout.id, to: display, flashPreview: true)
                    } label: {
                        Label(
                            isAssignedToCurrent ? "Active on \(display.name)" : "Use on \(display.name)",
                            systemImage: isAssignedToCurrent ? "checkmark.circle.fill" : "display"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isAssignedToCurrent)
                    .controlSize(.small)
                }

                if layout.isBuiltIn {
                    Button {
                        let copy = manager.duplicateLayout(layout)
                        uiState.selectedLayoutID = copy.id
                        uiState.selectedZoneID = copy.zones.first?.id
                    } label: {
                        Label("Duplicate to Edit", systemImage: "doc.on.doc")
                    }
                    .controlSize(.small)
                } else {
                    Button(role: .destructive) {
                        manager.deleteLayout(layout.id)
                        uiState.selectedLayoutID = manager.config.layouts.first?.id
                    } label: {
                        Image(systemName: "trash")
                    }
                    .controlSize(.small)
                    .help("Delete Custom Layout")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            // Canvas editing toolbar (enabled for custom layouts)
            if !layout.isBuiltIn {
                HStack(spacing: 8) {
                    Button {
                        addZone(to: layout)
                    } label: {
                        Label("Add Zone", systemImage: "plus.rectangle")
                    }

                    Button {
                        splitSelectedZone(in: layout, vertically: true)
                    } label: {
                        Label("Split Left/Right", systemImage: "rectangle.split.2x1")
                    }
                    .disabled(uiState.selectedZoneID == nil)

                    Button {
                        splitSelectedZone(in: layout, vertically: false)
                    } label: {
                        Label("Split Top/Bottom", systemImage: "rectangle.split.1x2")
                    }
                    .disabled(uiState.selectedZoneID == nil)

                    Button(role: .destructive) {
                        deleteSelectedZone(in: layout)
                    } label: {
                        Label("Remove Zone", systemImage: "minus.rectangle")
                    }
                    .disabled(uiState.selectedZoneID == nil || layout.zones.count <= 1)

                    Spacer()

                    Toggle("Snap to 5% Grid", isOn: $uiState.snapToGrid)
                        .toggleStyle(.checkbox)
                        .font(.caption)
                }
                .controlSize(.small)
                .padding(.horizontal, 16)
            } else {
                HStack {
                    Text("Built-in presets are read-only. Click \"Duplicate to Edit\" to customize zones by dragging, resizing, or splitting.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
            }

            // Interactive Monitor Canvas
            InteractiveZoneCanvas(
                layout: layout,
                uiState: uiState,
                isEditable: !layout.isBuiltIn,
                aspectRatio: canvasAspectRatio,
                onLayoutChanged: { updated in
                    manager.updateLayout(updated)
                }
            )
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Selected Zone Inspector Footer
            zoneInspectorFooter(for: layout)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
    }

    private var canvasAspectRatio: CGFloat {
        guard let display = selectedDisplay, display.visibleFrameCocoa.height > 0 else {
            return 16.0 / 10.0
        }
        let ratio = display.visibleFrameCocoa.width / display.visibleFrameCocoa.height
        return min(3.2, max(1.1, ratio))
    }

    private func zoneInspectorFooter(for layout: ZoneLayout) -> some View {
        HStack(spacing: 16) {
            if let zoneID = uiState.selectedZoneID,
               let index = layout.zones.firstIndex(where: { $0.id == zoneID }) {
                let zone = layout.zones[index]
                Text("Zone \(index + 1)")
                    .font(.subheadline.weight(.semibold))

                if !layout.isBuiltIn {
                    TextField("Zone Label", text: Binding(
                        get: { zone.name },
                        set: { newName in
                            var updated = layout
                            updated.zones[index].name = newName
                            manager.updateLayout(updated)
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 150)
                } else if !zone.name.isEmpty {
                    Text(zone.name)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(
                    "X: \(Int((zone.rect.x * 100).rounded()))%   Y: \(Int((zone.rect.y * 100).rounded()))%   W: \(Int((zone.rect.width * 100).rounded()))%   H: \(Int((zone.rect.height * 100).rounded()))%"
                )
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            } else {
                Text("Click any zone on the canvas to inspect or edit it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    // MARK: - Zone Mutation Helpers

    private func addZone(to layout: ZoneLayout) {
        var updated = layout
        let newZone = Zone(
            name: "Zone \(updated.zones.count + 1)",
            rect: NormalizedRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        )
        updated.zones.append(newZone)
        manager.updateLayout(updated)
        uiState.selectedZoneID = newZone.id
    }

    private func splitSelectedZone(in layout: ZoneLayout, vertically: Bool) {
        guard let zoneID = uiState.selectedZoneID,
              let index = layout.zones.firstIndex(where: { $0.id == zoneID }) else {
            return
        }
        var updated = layout
        let original = updated.zones[index]
        let (firstRect, secondRect) = vertically
            ? original.rect.splitVertically()
            : original.rect.splitHorizontally()

        updated.zones[index].rect = firstRect
        let newZone = Zone(
            name: original.name.isEmpty ? "" : "\(original.name) 2",
            rect: secondRect
        )
        updated.zones.insert(newZone, at: index + 1)
        manager.updateLayout(updated)
        uiState.selectedZoneID = newZone.id
    }

    private func deleteSelectedZone(in layout: ZoneLayout) {
        guard layout.zones.count > 1,
              let zoneID = uiState.selectedZoneID else {
            return
        }
        var updated = layout
        updated.zones.removeAll { $0.id == zoneID }
        manager.updateLayout(updated)
        uiState.selectedZoneID = updated.zones.first?.id
    }

    // MARK: - Settings & Shortcuts View (macOS HIG Grouped Form)

    private var settingsView: some View {
        Form {
            Section("General & Startup") {
                Toggle("Launch Zonesmith automatically at login", isOn: Binding(
                    get: { manager.launchAtLoginEnabled },
                    set: { manager.setLaunchAtLogin($0) }
                ))

                if manager.launchAtLoginRequiresApproval {
                    HStack {
                        Label("Approval required in System Settings → Login Items", systemImage: "exclamationmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("Open Login Items") {
                            manager.openLoginItemsSettings()
                        }
                        .controlSize(.small)
                    }
                }

                Toggle("Show menu bar icon", isOn: Binding(
                    get: { manager.config.showMenuBarIcon },
                    set: { manager.setShowMenuBarIcon($0) }
                ))

                if !manager.config.showMenuBarIcon {
                    Text("When hidden, press ⌃⌥⇧E or open Zonesmith from Spotlight / Applications anytime to return to Settings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Text("Welcome Guide")
                    Spacer()
                    Button("Show Onboarding…") {
                        manager.onOpenOnboardingRequested?()
                    }
                    .controlSize(.small)
                }
            }

            Section("Software Updates") {
                Toggle("Check for updates automatically", isOn: Binding(
                    get: { manager.config.checkForUpdatesAutomatically },
                    set: { manager.setCheckForUpdatesAutomatically($0) }
                ))

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Current Version: \(manager.updateChecker.currentVersionString)")
                            .font(.subheadline)
                        updateStatusCaption
                    }
                    Spacer()

                    if let update = manager.updateChecker.availableUpdate {
                        Button("Release Notes") {
                            manager.updateChecker.openReleaseNotes(update)
                        }
                        .controlSize(.small)

                        Button("Download \(update.version.description)") {
                            manager.updateChecker.openDownload(update)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    } else {
                        Button("Check Now") {
                            manager.checkForUpdatesNow()
                        }
                        .controlSize(.small)
                        .disabled(manager.updateChecker.state == .checking)
                    }
                }
            }

            Section("Snapping Behavior") {
                Toggle("Edge & corner drag snapping (Magnet-style)", isOn: Binding(
                    get: { manager.config.edgeSnapEnabled },
                    set: { manager.setEdgeSnapEnabled($0) }
                ))

                Toggle("Custom zones overlay while holding modifier", isOn: Binding(
                    get: { manager.config.dragSnapEnabled },
                    set: { manager.setDragSnapEnabled($0) }
                ))

                Picker("Activation modifier", selection: Binding(
                    get: { manager.config.dragActivationModifier },
                    set: {
                        manager.config.dragActivationModifier = $0
                        manager.saveConfig()
                    }
                )) {
                    ForEach(ModifierChoice.allCases) { mod in
                        Text(mod.displayName).tag(mod)
                    }
                }

                Picker("Multi-zone span modifier", selection: Binding(
                    get: { manager.config.multiZoneModifier },
                    set: {
                        manager.config.multiZoneModifier = $0
                        manager.saveConfig()
                    }
                )) {
                    ForEach(ModifierChoice.allCases) { mod in
                        Text(mod.displayName).tag(mod)
                    }
                }
            }

            Section("Overlay Appearance") {
                // Live native preview of the selected style, accent, corner radius & opacity
                overlayStylePreviewCard
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))

                Picker("Overlay style", selection: Binding(
                    get: { manager.config.overlayStyle },
                    set: { manager.setOverlayStyle($0) }
                )) {
                    ForEach(OverlayStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.segmented)

                HStack {
                    Text(manager.config.overlayStyle.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Preview on Screen") { manager.previewOverlayAppearance() }
                        .controlSize(.small)
                }

                HStack {
                    Text("Highlight accent")
                    Spacer()
                    HStack(spacing: 8) {
                        ForEach(OverlayAccent.allCases) { accent in
                            let selected = manager.config.overlayAccent == accent
                            Button {
                                manager.setOverlayAccent(accent)
                            } label: {
                                Circle()
                                    .fill(accent.swiftUIColor)
                                    .frame(width: 18, height: 18)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.white, lineWidth: selected ? 2 : 0)
                                    )
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.primary.opacity(selected ? 0.55 : 0.16), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(accent.displayName)
                        }
                    }
                }

                HStack {
                    Text("Corner radius")
                    Spacer()
                    Slider(value: Binding(
                        get: { manager.config.overlayCornerRadius },
                        set: {
                            manager.config.overlayCornerRadius = $0.rounded()
                            manager.saveConfig()
                        }
                    ), in: 6...24, step: 2)
                    .frame(width: 220)
                    Text("\(Int(manager.config.overlayCornerRadius)) pt")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }

                HStack {
                    Text("Gap between zones")
                    Spacer()
                    Slider(value: Binding(
                        get: { manager.config.zoneSpacing },
                        set: {
                            manager.config.zoneSpacing = $0.rounded()
                            manager.saveConfig()
                        }
                    ), in: 0...32, step: 2)
                    .frame(width: 220)
                    Text("\(Int(manager.config.zoneSpacing)) pt")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }

                HStack {
                    Text("Outer screen margin")
                    Spacer()
                    Slider(value: Binding(
                        get: { manager.config.outerMargin },
                        set: {
                            manager.config.outerMargin = $0.rounded()
                            manager.saveConfig()
                        }
                    ), in: 0...32, step: 2)
                    .frame(width: 220)
                    Text("\(Int(manager.config.outerMargin)) pt")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }

                HStack {
                    Text("Overlay opacity")
                    Spacer()
                    Slider(value: Binding(
                        get: { manager.config.overlayOpacity },
                        set: {
                            manager.config.overlayOpacity = $0
                            manager.saveConfig()
                        }
                    ), in: 0.15...0.65)
                    .frame(width: 220)
                    Text("\(Int((manager.config.overlayOpacity * 100).rounded()))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }

                Toggle("Show zone numbers", isOn: Binding(
                    get: { manager.config.showZoneNumbers },
                    set: {
                        manager.config.showZoneNumbers = $0
                        manager.saveConfig()
                    }
                ))

                Toggle("Show zone labels", isOn: Binding(
                    get: { manager.config.showZoneLabels },
                    set: {
                        manager.config.showZoneLabels = $0
                        manager.saveConfig()
                    }
                ))

                Toggle("Animate zone transitions", isOn: Binding(
                    get: { manager.config.animateOverlays },
                    set: {
                        manager.config.animateOverlays = $0
                        manager.saveConfig()
                    }
                ))
            }

            Section("Global Keyboard Shortcuts") {
                Toggle("Enable global keyboard shortcuts", isOn: Binding(
                    get: { manager.config.hotkeysEnabled },
                    set: { manager.setHotkeysEnabled($0) }
                ))

                Picker("Arrow keys (⌃⌥← → ↑ ↓)", selection: Binding(
                    get: { manager.config.arrowKeyMode },
                    set: {
                        manager.config.arrowKeyMode = $0
                        manager.saveConfig()
                    }
                )) {
                    ForEach(ArrowKeyMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                if manager.config.arrowKeyMode == .standardHalves {
                    shortcutRow("Left / Right / Top / Bottom Half", keys: "⌃⌥←  ⌃⌥→  ⌃⌥↑  ⌃⌥↓")
                } else {
                    shortcutRow("Previous / Next Zone", keys: "⌃⌥←  /  ⌃⌥→")
                    shortcutRow("Next / Previous Display", keys: "⌃⌥↑  /  ⌃⌥↓")
                }
                shortcutRow("Quarters (TL / TR / BL / BR)", keys: "⌃⌥U  ⌃⌥I  ⌃⌥J  ⌃⌥K")
                shortcutRow("Thirds (Left / Center / Right)", keys: "⌃⌥D  ⌃⌥F  ⌃⌥G")
                shortcutRow("Two Thirds (First / Last)", keys: "⌃⌥E  /  ⌃⌥T")
                shortcutRow("Center / Maximize", keys: "⌃⌥C  /  ⌃⌥⏎")
                shortcutRow("Restore pre-snap frame (Undo)", keys: "⌃⌥⌫  or  ⌃⌥Z")
                shortcutRow("Snap directly to FancyZone 1 – 9", keys: "⌃⌥1  …  ⌃⌥9")
                shortcutRow("Cycle Previous / Next FancyZone", keys: "⌃⌥[  /  ⌃⌥]")
                shortcutRow("Move window to Previous / Next Display", keys: "⌃⌥⌘←  /  ⌃⌥⌘→")
                shortcutRow("Open Layout Editor & Settings", keys: "⌃⌥⇧E")
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var updateStatusCaption: some View {
        switch manager.updateChecker.state {
        case .idle:
            Text("Checks GitHub Releases (duck28/zonesmith-for-mac)")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .checking:
            Text("Checking for updates…")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .upToDate(let date):
            Text("Up to date • Last checked \(date.formatted(date: .omitted, time: .shortened))")
                .font(.caption)
                .foregroundStyle(.green)
        case .updateAvailable(let update):
            Text("Zonesmith \(update.version.description) is available")
                .font(.caption.weight(.medium))
                .foregroundStyle(themeAccent)
        case .failed(let message):
            Text(message)
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private var overlayStylePreviewCard: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.18, blue: 0.34),
                    Color(red: 0.19, green: 0.25, blue: 0.44),
                    Color(red: 0.09, green: 0.13, blue: 0.24)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            HStack(spacing: max(4, CGFloat(manager.config.zoneSpacing) * 0.5)) {
                StyledZoneTileView(
                    number: 1,
                    name: "Left",
                    isHighlighted: false,
                    style: manager.config.overlayStyle,
                    accent: manager.config.overlayAccent,
                    cornerRadius: max(4, CGFloat(manager.config.overlayCornerRadius) * 0.65),
                    baseOpacity: manager.config.overlayOpacity,
                    showNumber: manager.config.showZoneNumbers,
                    showLabel: manager.config.showZoneLabels,
                    isCompactPreview: true
                )
                .frame(maxWidth: .infinity)

                StyledZoneTileView(
                    number: 2,
                    name: "Active Zone",
                    isHighlighted: true,
                    style: manager.config.overlayStyle,
                    accent: manager.config.overlayAccent,
                    cornerRadius: max(4, CGFloat(manager.config.overlayCornerRadius) * 0.65),
                    baseOpacity: manager.config.overlayOpacity,
                    showNumber: manager.config.showZoneNumbers,
                    showLabel: manager.config.showZoneLabels,
                    isCompactPreview: true
                )
                .frame(maxWidth: .infinity)
                .layoutPriority(1)

                StyledZoneTileView(
                    number: 3,
                    name: "Right",
                    isHighlighted: false,
                    style: manager.config.overlayStyle,
                    accent: manager.config.overlayAccent,
                    cornerRadius: max(4, CGFloat(manager.config.overlayCornerRadius) * 0.65),
                    baseOpacity: manager.config.overlayOpacity,
                    showNumber: manager.config.showZoneNumbers,
                    showLabel: manager.config.showZoneLabels,
                    isCompactPreview: true
                )
                .frame(maxWidth: .infinity)
            }
            .padding(10)
        }
        .frame(height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
        )
    }

    private func shortcutRow(_ title: String, keys: String) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
            Spacer()
            KeycapPill(keys: keys)
        }
    }
}

// MARK: - Interactive Zone Canvas

private struct InteractiveZoneCanvas: View {
    let layout: ZoneLayout
    @Bindable var uiState: LayoutEditorUIState
    let isEditable: Bool
    let aspectRatio: CGFloat
    let onLayoutChanged: (ZoneLayout) -> Void

    var body: some View {
        GeometryReader { outer in
            let fitted = fittedSize(in: outer.size, aspect: aspectRatio)
            ZStack(alignment: .topLeading) {
                // Monitor bezel background
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.22), lineWidth: 1.5)
                    )
                    .shadow(color: .black.opacity(0.1), radius: 8, y: 2)

                // Subtle 5% grid lines
                if isEditable {
                    GridPatternView(divisions: 20)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                // Editable zone rectangles
                ForEach(Array(layout.zones.enumerated()), id: \.element.id) { index, zone in
                    let isSelected = zone.id == uiState.selectedZoneID
                    let frame = CGRect(
                        x: CGFloat(zone.rect.x) * fitted.width,
                        y: CGFloat(zone.rect.y) * fitted.height,
                        width: CGFloat(zone.rect.width) * fitted.width,
                        height: CGFloat(zone.rect.height) * fitted.height
                    )

                    ZoneEditorTile(
                        number: index + 1,
                        name: zone.name,
                        isSelected: isSelected,
                        isEditable: isEditable,
                        onSelect: { uiState.selectedZoneID = zone.id },
                        onMove: { delta in
                            updateZoneRect(zoneID: zone.id) { start in
                                let dx = Double(delta.width / fitted.width)
                                let dy = Double(delta.height / fitted.height)
                                var next = NormalizedRect(
                                    x: start.x + dx,
                                    y: start.y + dy,
                                    width: start.width,
                                    height: start.height
                                )
                                next = uiState.snapToGrid ? next.snapped(step: 0.05) : next.clamped()
                                return next
                            }
                        },
                        onMoveEnded: {
                            uiState.dragStartRects.removeValue(forKey: zone.id)
                        },
                        onResizeBottomRight: { delta in
                            updateZoneRect(zoneID: zone.id) { start in
                                let dw = Double(delta.width / fitted.width)
                                let dh = Double(delta.height / fitted.height)
                                var next = NormalizedRect(
                                    x: start.x,
                                    y: start.y,
                                    width: max(NormalizedRect.minimumDimension, start.width + dw),
                                    height: max(NormalizedRect.minimumDimension, start.height + dh)
                                )
                                next = uiState.snapToGrid ? next.snapped(step: 0.05) : next.clamped()
                                return next
                            }
                        },
                        onResizeRight: { deltaX in
                            updateZoneRect(zoneID: zone.id) { start in
                                let dw = Double(deltaX / fitted.width)
                                var next = NormalizedRect(
                                    x: start.x,
                                    y: start.y,
                                    width: max(NormalizedRect.minimumDimension, start.width + dw),
                                    height: start.height
                                )
                                next = uiState.snapToGrid ? next.snapped(step: 0.05) : next.clamped()
                                return next
                            }
                        },
                        onResizeBottom: { deltaY in
                            updateZoneRect(zoneID: zone.id) { start in
                                let dh = Double(deltaY / fitted.height)
                                var next = NormalizedRect(
                                    x: start.x,
                                    y: start.y,
                                    width: start.width,
                                    height: max(NormalizedRect.minimumDimension, start.height + dh)
                                )
                                next = uiState.snapToGrid ? next.snapped(step: 0.05) : next.clamped()
                                return next
                            }
                        },
                        onResizeEnded: {
                            uiState.dragStartRects.removeValue(forKey: zone.id)
                        }
                    )
                    .frame(width: max(28, frame.width - 6), height: max(28, frame.height - 6))
                    .position(x: frame.midX, y: frame.midY)
                }
            }
            .frame(width: fitted.width, height: fitted.height)
            .position(x: outer.size.width / 2, y: outer.size.height / 2)
        }
    }

    private func updateZoneRect(zoneID: UUID, transform: (NormalizedRect) -> NormalizedRect) {
        guard isEditable,
              let index = layout.zones.firstIndex(where: { $0.id == zoneID }) else {
            return
        }
        let start = uiState.dragStartRects[zoneID] ?? layout.zones[index].rect
        if uiState.dragStartRects[zoneID] == nil {
            uiState.dragStartRects[zoneID] = start
        }
        var updated = layout
        updated.zones[index].rect = transform(start)
        onLayoutChanged(updated)
    }

    private func fittedSize(in container: CGSize, aspect: CGFloat) -> CGSize {
        guard container.width > 0, container.height > 0 else { return CGSize(width: 400, height: 250) }
        let widthLimitedHeight = container.width / aspect
        if widthLimitedHeight <= container.height {
            return CGSize(width: container.width, height: widthLimitedHeight)
        } else {
            return CGSize(width: container.height * aspect, height: container.height)
        }
    }
}

private struct ZoneEditorTile: View {
    @Environment(\.themeAccent) private var themeAccent
    let number: Int
    let name: String
    let isSelected: Bool
    let isEditable: Bool
    let onSelect: () -> Void
    let onMove: (CGSize) -> Void
    let onMoveEnded: () -> Void
    let onResizeBottomRight: (CGSize) -> Void
    let onResizeRight: (CGFloat) -> Void
    let onResizeBottom: (CGFloat) -> Void
    let onResizeEnded: () -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? themeAccent.opacity(0.24) : Color.secondary.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isSelected ? themeAccent : Color.primary.opacity(0.28),
                            lineWidth: isSelected ? 2.5 : 1.2
                        )
                )

            VStack(spacing: 2) {
                Text("\(number)")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(isSelected ? themeAccent : Color.primary)
                if !name.isEmpty {
                    Text(name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .allowsHitTesting(false)

            if isEditable && isSelected {
                // Right edge resize handle
                HStack {
                    Spacer()
                    Capsule()
                        .fill(themeAccent)
                        .frame(width: 5, height: 26)
                        .padding(.trailing, 3)
                        .contentShape(Rectangle().inset(by: -8))
                        .gesture(
                            DragGesture(coordinateSpace: .global)
                                .onChanged { value in onResizeRight(value.translation.width) }
                                .onEnded { _ in onResizeEnded() }
                        )
                }

                // Bottom edge resize handle
                VStack {
                    Spacer()
                    Capsule()
                        .fill(themeAccent)
                        .frame(width: 26, height: 5)
                        .padding(.bottom, 3)
                        .contentShape(Rectangle().inset(by: -8))
                        .gesture(
                            DragGesture(coordinateSpace: .global)
                                .onChanged { value in onResizeBottom(value.translation.height) }
                                .onEnded { _ in onResizeEnded() }
                        )
                }

                // Bottom-right corner resize handle
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Circle()
                            .fill(themeAccent)
                            .frame(width: 11, height: 11)
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            .padding(3)
                            .contentShape(Rectangle().inset(by: -6))
                            .gesture(
                                DragGesture(coordinateSpace: .global)
                                    .onChanged { value in onResizeBottomRight(value.translation) }
                                    .onEnded { _ in onResizeEnded() }
                            )
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .gesture(
            DragGesture(coordinateSpace: .global)
                .onChanged { value in
                    onSelect()
                    if isEditable {
                        onMove(value.translation)
                    }
                }
                .onEnded { _ in
                    if isEditable {
                        onMoveEnded()
                    }
                }
        )
    }
}

private struct GridPatternView: View {
    let divisions: Int

    var body: some View {
        Canvas { context, size in
            var path = Path()
            for i in 1..<divisions {
                let x = size.width * CGFloat(i) / CGFloat(divisions)
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))

                let y = size.height * CGFloat(i) / CGFloat(divisions)
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(path, with: .color(Color.primary.opacity(0.06)), lineWidth: 0.75)
        }
        .allowsHitTesting(false)
    }
}
