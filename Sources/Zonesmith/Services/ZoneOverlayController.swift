import AppKit
import ZonesmithCore
import SwiftUI

enum OverlayDisplayMode: Equatable {
    case zones(layout: ZoneLayout, highlightedIndices: Set<Int>, isMultiZoneSpan: Bool)
    case singlePreview(rect: NormalizedRect, title: String)
}

@Observable
@MainActor
final class OverlayScreenState {
    var mode: OverlayDisplayMode
    var spacing: CGFloat = 0
    var outerMargin: CGFloat = 0
    var showNumbers: Bool = true
    var showLabels: Bool = true
    var style: OverlayStyle = .systemGlass
    var accent: OverlayAccent = .system
    var cornerRadius: CGFloat = 14
    var overlayOpacity: Double = 0.32
    var animateOverlays: Bool = true

    init(mode: OverlayDisplayMode, config: AppConfiguration) {
        self.mode = mode
        apply(mode: mode, config: config)
    }

    func apply(mode: OverlayDisplayMode, config: AppConfiguration) {
        self.mode = mode
        spacing = CGFloat(config.zoneSpacing)
        outerMargin = CGFloat(config.outerMargin)
        showNumbers = config.showZoneNumbers
        showLabels = config.showZoneLabels
        style = config.overlayStyle
        accent = config.overlayAccent
        cornerRadius = CGFloat(config.overlayCornerRadius)
        overlayOpacity = config.overlayOpacity
        animateOverlays = config.animateOverlays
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
                config: config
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
            config: config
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
        durationSeconds: Double = 0.9,
        highlightedIndices: Set<Int> = []
    ) {
        hide()
        showPanel(
            for: display,
            mode: .zones(layout: layout, highlightedIndices: highlightedIndices, isMultiZoneSpan: false),
            config: config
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
        config: AppConfiguration
    ) {
        let state: OverlayScreenState
        if let existing = states[display.id] {
            existing.apply(mode: mode, config: config)
            state = existing
        } else {
            state = OverlayScreenState(mode: mode, config: config)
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

                        StyledZoneTileView(
                            number: index + 1,
                            name: zone.name,
                            isHighlighted: isHighlighted,
                            style: state.style,
                            accent: state.accent,
                            cornerRadius: state.cornerRadius,
                            baseOpacity: state.overlayOpacity,
                            showNumber: state.showNumbers,
                            showLabel: state.showLabels
                        )
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .animation(state.animateOverlays ? .easeOut(duration: 0.12) : nil, value: isHighlighted)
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
                        StyledSpanOutline(style: state.style, accent: state.accent, cornerRadius: state.cornerRadius)
                            .frame(width: combinedFrame.width, height: combinedFrame.height)
                            .position(x: combinedFrame.midX, y: combinedFrame.midY)
                            .animation(state.animateOverlays ? .easeOut(duration: 0.12) : nil, value: combinedFrame)
                    }

                case .singlePreview(let normalizedRect, let title):
                    let rect = ZoneGeometryEngine.zoneRectInLocalOverlay(
                        normalized: normalizedRect,
                        containerSize: containerSize,
                        spacing: state.spacing,
                        outerMargin: state.outerMargin
                    )
                    StyledSnapPreview(
                        title: title,
                        style: state.style,
                        accent: state.accent,
                        cornerRadius: state.cornerRadius,
                        baseOpacity: state.overlayOpacity
                    )
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                    .animation(
                        state.animateOverlays ? .spring(response: 0.18, dampingFraction: 0.85) : nil,
                        value: rect
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
    }
}
