import AppKit
import MacZonesCore
import SwiftUI

struct MenuBarView: View {
    @Bindable var manager: ZoneManager
    @Bindable var uiState: MenuBarUIState
    let openEditor: () -> Void

    private var activeDisplay: DisplayDescriptor? {
        if let id = uiState.selectedDisplayID,
           let match = manager.displays.first(where: { $0.id == id }) {
            return match
        }
        return manager.displays.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            headerSection

            if !manager.accessibilityTrusted {
                permissionBanner
            }

            if manager.displays.count > 1 {
                displayPicker
            }

            if let display = activeDisplay {
                layoutGridSection(for: display)
                quickZonesSection(for: display)
            }

            Divider()
            standardSnapSection
            Divider()
            quickTogglesSection
            Divider()
            footerSection
        }
        .padding(14)
        .frame(width: 356)
        .onAppear {
            manager.refreshDisplays()
            manager.refreshAccessibilityStatus()
            manager.refreshLaunchAtLoginStatus()
            if uiState.selectedDisplayID == nil {
                uiState.selectedDisplayID = manager.displays.first?.id
            }
        }
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            AppIconBadgeView(size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("MacZones")
                    .font(.headline)
                Text("Edges snap • Hold \(manager.config.dragActivationModifier.symbol) for custom zones")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Circle()
                .fill(manager.accessibilityTrusted ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
                .help(manager.accessibilityTrusted ? "Accessibility Enabled" : "Accessibility Permission Required")
        }
    }

    private var permissionBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Accessibility Permission Required", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
            Text("MacZones needs Accessibility access to detect window drags and snap windows. If MacZones is already listed after an update, remove it (−) and re-add it.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Open Accessibility Settings") {
                    manager.requestAccessibilityPermission()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("Check Again") {
                    manager.refreshAccessibilityStatus()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.orange.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
                )
        )
    }

    private var displayPicker: some View {
        Picker("Display", selection: Binding(
            get: { activeDisplay?.id ?? "" },
            set: { uiState.selectedDisplayID = $0 }
        )) {
            ForEach(manager.displays) { display in
                Text(display.isPrimary ? "\(display.name) (Main)" : display.name)
                    .tag(display.id)
            }
        }
        .pickerStyle(.segmented)
    }

    private func layoutGridSection(for display: DisplayDescriptor) -> some View {
        let currentLayout = manager.layout(for: display)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Zone Layout")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Preview") {
                    manager.previewLayout(currentLayout, on: display)
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }

            let columns = [
                GridItem(.flexible(), spacing: 7),
                GridItem(.flexible(), spacing: 7),
                GridItem(.flexible(), spacing: 7)
            ]

            LazyVGrid(columns: columns, spacing: 7) {
                ForEach(manager.config.layouts) { layout in
                    let isSelected = layout.id == currentLayout.id
                    Button {
                        manager.assignLayout(layout.id, to: display, flashPreview: true)
                    } label: {
                        VStack(spacing: 3) {
                            LayoutThumbnailView(layout: layout, isSelected: isSelected)
                                .frame(height: 40)
                            Text(layout.name)
                                .font(.caption2.weight(isSelected ? .semibold : .regular))
                                .lineLimit(1)
                                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                        }
                        .padding(4)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func quickZonesSection(for display: DisplayDescriptor) -> some View {
        let currentLayout = manager.layout(for: display)
        return HStack(spacing: 5) {
            Text("Zones")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ForEach(Array(currentLayout.zones.prefix(6).enumerated()), id: \.element.id) { index, _ in
                Button("\(index + 1)") {
                    manager.snapActiveWindow(toZoneIndex: index)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Snap active window to Zone \(index + 1) (⌃⌥\(index + 1))")
            }

            Spacer()

            Button {
                manager.undoSnapActiveWindow()
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Restore Pre-Snap Frame (⌃⌥⌫ / ⌃⌥Z)")
        }
    }

    private var standardSnapSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Standard Window Snap")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            // Row 1: Halves + Maximize + Center
            HStack(spacing: 5) {
                standardSnapButton(.leftHalf, icon: "rectangle.lefthalf.filled")
                standardSnapButton(.rightHalf, icon: "rectangle.righthalf.filled")
                standardSnapButton(.topHalf, icon: "rectangle.tophalf.filled")
                standardSnapButton(.bottomHalf, icon: "rectangle.bottomhalf.filled")
                standardSnapButton(.center, icon: "rectangle.center.inset.filled")
                standardSnapButton(.maximize, icon: "arrow.up.left.and.arrow.down.right")
            }

            // Row 2: Quarters + Thirds
            HStack(spacing: 5) {
                standardSnapButton(.topLeftQuarter, icon: "rectangle.inset.topleft.filled")
                standardSnapButton(.topRightQuarter, icon: "rectangle.inset.topright.filled")
                standardSnapButton(.bottomLeftQuarter, icon: "rectangle.inset.bottomleft.filled")
                standardSnapButton(.bottomRightQuarter, icon: "rectangle.inset.bottomright.filled")
                standardSnapButton(.leftThird, icon: "sidebar.left")
                standardSnapButton(.rightThird, icon: "sidebar.right")
            }
        }
    }

    private func standardSnapButton(_ action: StandardSnapAction, icon: String) -> some View {
        Button {
            manager.snapActiveWindow(toStandard: action)
        } label: {
            Image(systemName: icon)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help("\(action.displayName) (\(action.shortcutLabel))")
    }

    private var quickTogglesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(
                get: { manager.config.edgeSnapEnabled },
                set: { manager.setEdgeSnapEnabled($0) }
            )) {
                Text("Edge & corner snapping")
                    .font(.subheadline)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Toggle(isOn: Binding(
                get: { manager.config.dragSnapEnabled },
                set: { manager.setDragSnapEnabled($0) }
            )) {
                Text("Custom zones on drag (\(manager.config.dragActivationModifier.displayName))")
                    .font(.subheadline)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Toggle(isOn: Binding(
                get: { manager.config.hotkeysEnabled },
                set: { manager.setHotkeysEnabled($0) }
            )) {
                Text("Global keyboard shortcuts (⌃⌥)")
                    .font(.subheadline)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Toggle(isOn: Binding(
                get: { manager.launchAtLoginEnabled },
                set: { manager.setLaunchAtLogin($0) }
            )) {
                Text("Launch at Login")
                    .font(.subheadline)
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Toggle(isOn: Binding(
                get: { manager.config.showMenuBarIcon },
                set: { manager.setShowMenuBarIcon($0) }
            )) {
                Text("Show Menu Bar Icon")
                    .font(.subheadline)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .help("When hidden, press ⌃⌥⇧E or reopen MacZones from Spotlight/Applications to open settings.")

            if manager.launchAtLoginRequiresApproval {
                Button("Approve in Login Items…") {
                    manager.openLoginItemsSettings()
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        }
    }

    private var footerSection: some View {
        HStack {
            Button {
                openEditor()
            } label: {
                Label("Layout Editor & Settings…", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }
}

/// Reusable MacZones app logo badge (renders the bundled AppIcon when available, with vector fallback).
struct AppIconBadgeView: View {
    let size: CGFloat

    var body: some View {
        if let appIcon = NSApplication.shared.applicationIconImage, appIcon.isValid {
            Image(nsImage: appIcon)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.14, green: 0.27, blue: 0.62), Color(red: 0.08, green: 0.12, blue: 0.28)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "rectangle.3.group.fill")
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
        }
    }
}
