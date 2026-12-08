import MacZonesCore
import SwiftUI

@Observable
@MainActor
final class OnboardingUIState {
    var step: Int = 0
}

/// First-launch macOS HIG onboarding assistant (4 concise steps).
struct OnboardingView: View {
    @Bindable var manager: ZoneManager
    @Bindable var uiState: OnboardingUIState
    let onFinish: () -> Void

    private let totalSteps = 4

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch uiState.step {
                case 0: welcomeStep
                case 1: accessibilityStep
                case 2: styleAndLayoutStep
                default: readyStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 32)
            .padding(.top, 28)
            .padding(.bottom, 20)

            Divider()

            // Native macOS assistant footer bar
            HStack {
                if uiState.step > 0 {
                    Button("Back") {
                        uiState.step -= 1
                    }
                    .controlSize(.large)
                } else {
                    Button("Skip") {
                        finishOnboarding()
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 6) {
                    ForEach(0..<totalSteps, id: \.self) { index in
                        Circle()
                            .fill(index == uiState.step ? Color.accentColor : Color.primary.opacity(0.18))
                            .frame(width: 7, height: 7)
                    }
                }

                Spacer()

                if uiState.step < totalSteps - 1 {
                    Button("Continue") {
                        uiState.step += 1
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("Start Using MacZones") {
                        finishOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 560, height: 470)
        .onAppear {
            manager.refreshDisplays()
            manager.refreshAccessibilityStatus()
            manager.refreshLaunchAtLoginStatus()
        }
    }

    // MARK: - Step 1: Welcome

    private var welcomeStep: some View {
        VStack(spacing: 20) {
            AppIconBadgeView(size: 76)
                .shadow(color: .black.opacity(0.18), radius: 12, y: 4)

            VStack(spacing: 6) {
                Text("Welcome to MacZones")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text("Precision window snapping and custom layouts, built natively for macOS.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            VStack(alignment: .leading, spacing: 14) {
                featureRow(
                    icon: "rectangle.lefthalf.inset.filled",
                    title: "Edge & Corner Snapping",
                    detail: "Drag windows to screen edges for halves, top to maximize, or corners for quarters."
                )
                featureRow(
                    icon: "rectangle.3.group.fill",
                    title: "Custom FancyZones Overlays",
                    detail: "Hold Shift (⇧) while dragging to snap into per-display zones—or ⇧⌥ to span multiple."
                )
                featureRow(
                    icon: "command",
                    title: "Fast Keyboard Shortcuts",
                    detail: "Full Magnet-style shortcuts (⌃⌥←/→/↑/↓) and direct zone snapping (⌃⌥1–9)."
                )
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            )
        }
    }

    // MARK: - Step 2: Accessibility Permission

    private var accessibilityStep: some View {
        VStack(spacing: 18) {
            Image(systemName: manager.accessibilityTrusted ? "checkmark.shield.fill" : "hand.raised.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(manager.accessibilityTrusted ? Color.green : Color.accentColor)

            VStack(spacing: 6) {
                Text("Enable Accessibility Access")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text("macOS requires Accessibility permission so MacZones can detect window drags and move or resize windows. Everything stays 100% local on your Mac.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }

            HStack(spacing: 10) {
                Circle()
                    .fill(manager.accessibilityTrusted ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                Text(manager.accessibilityTrusted ? "Accessibility Access Granted" : "Waiting for Accessibility Permission")
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill((manager.accessibilityTrusted ? Color.green : Color.orange).opacity(0.12))
            )

            if !manager.accessibilityTrusted {
                HStack(spacing: 10) {
                    Button("Open Accessibility Settings") {
                        manager.requestAccessibilityPermission()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)

                    Button("Check Again") {
                        manager.refreshAccessibilityStatus()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                }

                Text("Turn on MacZones in System Settings → Privacy & Security → Accessibility. This screen updates automatically once enabled.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
        }
    }

    // MARK: - Step 3: Starter Layout & Overlay Style

    private var styleAndLayoutStep: some View {
        let primaryDisplay = manager.displays.first
        let currentLayoutID = primaryDisplay.map { manager.layout(for: $0).id } ?? manager.config.defaultLayoutID
        let featuredLayouts = Array(manager.config.layouts.prefix(4))

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Choose Your Layout & Style")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                Text("Pick a starting zone grid and native overlay look. You can customize both anytime.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            // 4 starter layouts
            HStack(spacing: 10) {
                ForEach(featuredLayouts) { layout in
                    let isSelected = layout.id == currentLayoutID
                    Button {
                        if let display = primaryDisplay {
                            manager.assignLayout(layout.id, to: display, flashPreview: false)
                        } else {
                            manager.config.defaultLayoutID = layout.id
                            manager.saveConfig()
                        }
                    } label: {
                        VStack(spacing: 6) {
                            LayoutThumbnailView(layout: layout, isSelected: isSelected)
                                .frame(height: 54)
                            Text(layout.name)
                                .font(.caption.weight(isSelected ? .semibold : .regular))
                                .lineLimit(1)
                                .foregroundStyle(isSelected ? Color.accentColor : .primary)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.035))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                                            lineWidth: isSelected ? 1.5 : 1
                                        )
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // Native HIG overlay style selector
            VStack(alignment: .leading, spacing: 8) {
                Text("Overlay Style")
                    .font(.subheadline.weight(.semibold))

                Picker("Overlay Style", selection: Binding(
                    get: { manager.config.overlayStyle },
                    set: {
                        manager.config.overlayStyle = $0
                        manager.saveConfig()
                    }
                )) {
                    ForEach(OverlayStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text(manager.config.overlayStyle.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Accent swatch row
            HStack(spacing: 10) {
                Text("Highlight Accent")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                ForEach(OverlayAccent.allCases) { accent in
                    let selected = manager.config.overlayAccent == accent
                    Button {
                        manager.config.overlayAccent = accent
                        manager.saveConfig()
                    } label: {
                        Circle()
                            .fill(accent.swiftUIColor)
                            .frame(width: 20, height: 20)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white, lineWidth: selected ? 2.5 : 0)
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.primary.opacity(selected ? 0.55 : 0.15), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(accent.displayName)
                }
            }
        }
    }

    // MARK: - Step 4: Startup, Updates & Ready

    private var readyStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("You’re All Set")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text("MacZones lives quietly in your menu bar. Configure startup and update preferences below:")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 0) {
                Toggle(isOn: Binding(
                    get: { manager.launchAtLoginEnabled },
                    set: { manager.setLaunchAtLogin($0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Launch at Login")
                            .font(.subheadline.weight(.medium))
                        Text("Start MacZones automatically whenever you sign in to macOS.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)

                Divider()

                Toggle(isOn: Binding(
                    get: { manager.config.checkForUpdatesAutomatically },
                    set: { manager.setCheckForUpdatesAutomatically($0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Check for Updates Automatically")
                            .font(.subheadline.weight(.medium))
                        Text("Periodically check GitHub Releases for newer versions of MacZones.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            )

            // Quick cheat sheet
            VStack(alignment: .leading, spacing: 8) {
                Text("Quick Tips")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack {
                    Text("Snap to custom zones while dragging")
                        .font(.caption)
                    Spacer()
                    KeycapPill(keys: "Hold ⇧")
                }
                HStack {
                    Text("Snap halves or maximize")
                        .font(.caption)
                    Spacer()
                    KeycapPill(keys: "⌃⌥← → ↑ ↓ ⏎")
                }
                HStack {
                    Text("Open Layout Editor & Settings anytime")
                        .font(.caption)
                    Spacer()
                    KeycapPill(keys: "⌃⌥⇧E")
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.03))
            )
        }
    }

    private func featureRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 26, alignment: .center)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func finishOnboarding() {
        manager.completeOnboarding()
        onFinish()
    }
}
