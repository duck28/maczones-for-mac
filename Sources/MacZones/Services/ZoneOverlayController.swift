import AppKit
import MacZonesCore
import SwiftUI

enum OverlayDisplayMode: Equatable {
    case zones(layout: ZoneLayout, highlightedIndices: Set<Int>, isMultiZoneSpan: Bool)
    case singlePreview(rect: NormalizedRect, title: String)
}

@Observable
@MainActor
final class OverlayScreenState {
    var mode: OverlayDisplayMode
    var spacing: CGFloat
    var outerMargin: CGFloat
    var showNumbers: Bool
    var overlayOpacity: Double

    init(
        mode: OverlayDisplayMode,
        spacing: CGFloat,
        outerMargin: CGFloat,
        showNumbers: Bool,
        overlayOpacity: Double
    ) {
        self.mode = mode
        self.spacing = spacing
        self.outerMargin = outerMargin
        self.showNumbers = showNumbers
        self.overlayOpacity = overlayOpacity
    }
}

/// Manages translucent, click-through overlay panels on each connected display.
@MainActor
final class ZoneOverlayController {
    private var panels: [String: NSPanel] = [:]
    private var states: [String: OverlayScreenState] = [:]
    private var previewDismissTask: Task<Void, Never>?

    private(set) var isVisible: Bool = false
    private(set) var isShowingZonesOverlay: Bool = false

    func showZones(
        displays: [DisplayDescriptor],
        config: AppConfiguration
    ) {
        previewDismissTask?.cancel()
        previewDismissTask = nil

        pruneRemovedPanels(keeping: Set(displays.map(\.id)))

        for display in displays {
            let layout = config.layout(for: display.id)
            showPanel(
                for: display,
                mode: .zones(layout: layout, highlightedIndices: [], isMultiZoneSpan: false),
                spacing: CGFloat(config.zoneSpacing),
                outerMargin: CGFloat(config.outerMargin),
                showNumbers: config.showZoneNumbers,
                overlayOpacity: config.overlayOpacity
            )
        }

        isVisible = true
        isShowingZonesOverlay = true
    }

    func updateZoneHighlight(displayID: String?, zoneIndices: [Int], isMultiZone: Bool) {
        let indexSet = Set(zoneIndices)
        let spanning = isMultiZone && indexSet.count > 1
        for (id, state) in states {
            guard case .zones(let layout, let currentIndices, let currentSpan) = state.mode else { continue }
            if id == displayID {
                if currentIndices != indexSet || currentSpan != spanning {
                    state.mode = .zones(
                        layout: layout,
                        highlightedIndices: indexSet,
                        isMultiZoneSpan: spanning
                    )
                }
            } else if !currentIndices.isEmpty || currentSpan {
                state.mode = .zones(layout: layout, highlightedIndices: [], isMultiZoneSpan: false)
            }
        }
    }

    /// Shows a sleek Magnet-style ghost preview rectangle on a single display when dragging to an edge or corner.
    func showEdgeSnapPreview(
        display: DisplayDescriptor,
        action: StandardSnapAction,
        config: AppConfiguration
    ) {
        previewDismissTask?.cancel()
        previewDismissTask = nil

        // Hide panels on other displays.
        for (id, panel) in panels where id != display.id {
            panel.orderOut(nil)
        }

        showPanel(
            for: display,
            mode: .singlePreview(rect: action.normalizedRect, title: action.displayName),
            spacing: CGFloat(config.zoneSpacing),
            outerMargin: CGFloat(config.outerMargin),
            showNumbers: config.showZoneNumbers,
            overlayOpacity: config.overlayOpacity
        )

        isVisible = true
        isShowingZonesOverlay = false
    }

    func hide() {
        previewDismissTask?.cancel()
        previewDismissTask = nil
        for panel in panels.values {
            panel.orderOut(nil)
        }
        isVisible = false
        isShowingZonesOverlay = false
    }

    /// Briefly flashes a layout overlay on a display as visual feedback.
    func flashPreview(
        display: DisplayDescriptor,
        layout: ZoneLayout,
        config: AppConfiguration,
        durationSeconds: Double = 0.9
    ) {
        hide()
        showPanel(
            for: display,
            mode: .zones(layout: layout, highlightedIndices: [], isMultiZoneSpan: false),
            spacing: CGFloat(config.zoneSpacing),
            outerMargin: CGFloat(config.outerMargin),
            showNumbers: config.showZoneNumbers,
            overlayOpacity: config.overlayOpacity
        )
        isVisible = true
        isShowingZonesOverlay = true

        previewDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(durationSeconds))
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    private func pruneRemovedPanels(keeping activeIDs: Set<String>) {
        for (id, panel) in panels where !activeIDs.contains(id) {
            panel.orderOut(nil)
            panels.removeValue(forKey: id)
            states.removeValue(forKey: id)
        }
    }

    private func showPanel(
        for display: DisplayDescriptor,
        mode: OverlayDisplayMode,
        spacing: CGFloat,
        outerMargin: CGFloat,
        showNumbers: Bool,
        overlayOpacity: Double
    ) {
        let state: OverlayScreenState
        if let existing = states[display.id] {
            existing.mode = mode
            existing.spacing = spacing
            existing.outerMargin = outerMargin
            existing.showNumbers = showNumbers
            existing.overlayOpacity = overlayOpacity
            state = existing
        } else {
            state = OverlayScreenState(
                mode: mode,
                spacing: spacing,
                outerMargin: outerMargin,
                showNumbers: showNumbers,
                overlayOpacity: overlayOpacity
            )
            states[display.id] = state
        }

        let panel: NSPanel
        if let existingPanel = panels[display.id] {
            panel = existingPanel
            panel.setFrame(display.visibleFrameCocoa, display: true)
        } else {
            panel = NSPanel(
                contentRect: display.visibleFrameCocoa,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.contentView = NSHostingView(rootView: ZoneOverlayCanvasView(state: state))
            panels[display.id] = panel
        }

        panel.orderFrontRegardless()
    }
}

private struct ZoneOverlayCanvasView: View {
    let state: OverlayScreenState

    var body: some View {
        GeometryReader { proxy in
            let containerSize = proxy.size
            ZStack(alignment: .topLeading) {
                switch state.mode {
                case .zones(let layout, let highlightedIndices, let isMultiZoneSpan):
                    ForEach(Array(layout.zones.enumerated()), id: \.element.id) { index, zone in
                        let rect = ZoneGeometryEngine.zoneRectInLocalOverlay(
                            normalized: zone.rect,
                            containerSize: containerSize,
                            spacing: state.spacing,
                            outerMargin: state.outerMargin
                        )
                        let isHighlighted = highlightedIndices.contains(index)

                        ZoneOverlayTile(
                            number: index + 1,
                            name: zone.name,
                            isHighlighted: isHighlighted,
                            showNumber: state.showNumbers,
                            baseOpacity: state.overlayOpacity
                        )
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .animation(.easeOut(duration: 0.12), value: isHighlighted)
                    }

                    if isMultiZoneSpan,
                       let combined = ZoneGeometryEngine.combinedRect(
                           for: Array(highlightedIndices),
                           in: layout
                       ) {
                        let combinedFrame = ZoneGeometryEngine.zoneRectInLocalOverlay(
                            normalized: combined,
                            containerSize: containerSize,
                            spacing: state.spacing,
                            outerMargin: state.outerMargin
                        )
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 3.5)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.14))
                            )
                            .frame(width: combinedFrame.width, height: combinedFrame.height)
                            .position(x: combinedFrame.midX, y: combinedFrame.midY)
                            .animation(.easeOut(duration: 0.12), value: combinedFrame)
                    }

                case .singlePreview(let normalizedRect, let title):
                    let rect = ZoneGeometryEngine.zoneRectInLocalOverlay(
                        normalized: normalizedRect,
                        containerSize: containerSize,
                        spacing: state.spacing,
                        outerMargin: state.outerMargin
                    )
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor.opacity(min(0.32, max(0.16, state.overlayOpacity * 0.75))))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.accentColor.opacity(0.95), lineWidth: 2.5)
                        )
                        .overlay {
                            Text(title)
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.black.opacity(0.45))
                                )
                        }
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .animation(.spring(response: 0.18, dampingFraction: 0.85), value: rect)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
    }
}

private struct ZoneOverlayTile: View {
    let number: Int
    let name: String
    let isHighlighted: Bool
    let showNumber: Bool
    let baseOpacity: Double

    var body: some View {
        let clampedOpacity = min(0.75, max(0.12, baseOpacity))
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(
                isHighlighted
                    ? Color.accentColor.opacity(min(0.55, clampedOpacity + 0.18))
                    : Color.black.opacity(clampedOpacity)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isHighlighted ? Color.accentColor : Color.white.opacity(0.45),
                        lineWidth: isHighlighted ? 3 : 1.5
                    )
            )
            .overlay {
                if showNumber {
                    VStack(spacing: 4) {
                        Text("\(number)")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.45), radius: 4, y: 1)

                        if !name.isEmpty {
                            Text(name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.9))
                                .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isHighlighted ? Color.accentColor.opacity(0.85) : Color.black.opacity(0.35))
                    )
                }
            }
    }
}
