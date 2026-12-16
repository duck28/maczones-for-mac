import CoreGraphics
import Foundation

/// Normalized rectangle in `[0, 1] x [0, 1]` using top-left origin `(0, 0)`.
public struct NormalizedRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public static let minimumDimension: Double = 0.05

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2.0 }
    public var midY: Double { y + height / 2.0 }
    public var area: Double { width * height }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    public func clamped() -> NormalizedRect {
        let clampedW = min(1.0, max(Self.minimumDimension, width))
        let clampedH = min(1.0, max(Self.minimumDimension, height))
        let clampedX = min(1.0 - clampedW, max(0.0, x))
        let clampedY = min(1.0 - clampedH, max(0.0, y))
        return NormalizedRect(x: clampedX, y: clampedY, width: clampedW, height: clampedH)
    }

    public func snapped(step: Double = 0.05) -> NormalizedRect {
        guard step > 0 else { return clamped() }
        func snap(_ value: Double) -> Double {
            (value / step).rounded() * step
        }
        let sx = snap(x)
        let sy = snap(y)
        let sMaxX = snap(maxX)
        let sMaxY = snap(maxY)
        return NormalizedRect(
            x: sx,
            y: sy,
            width: max(step, sMaxX - sx),
            height: max(step, sMaxY - sy)
        ).clamped()
    }

    public func contains(_ point: CGPoint) -> Bool {
        Double(point.x) >= minX &&
        Double(point.x) <= maxX &&
        Double(point.y) >= minY &&
        Double(point.y) <= maxY
    }

    public func union(with other: NormalizedRect) -> NormalizedRect {
        let left = min(minX, other.minX)
        let top = min(minY, other.minY)
        let right = max(maxX, other.maxX)
        let bottom = max(maxY, other.maxY)
        return NormalizedRect(x: left, y: top, width: right - left, height: bottom - top).clamped()
    }

    public func intersects(_ other: NormalizedRect, tolerance: Double = 0.001) -> Bool {
        minX < other.maxX - tolerance &&
        maxX > other.minX + tolerance &&
        minY < other.maxY - tolerance &&
        maxY > other.minY + tolerance
    }

    /// Splits the rectangle vertically into left and right halves.
    public func splitVertically() -> (NormalizedRect, NormalizedRect) {
        let halfW = width / 2.0
        let left = NormalizedRect(x: x, y: y, width: halfW, height: height).clamped()
        let right = NormalizedRect(x: x + halfW, y: y, width: width - halfW, height: height).clamped()
        return (left, right)
    }

    /// Splits the rectangle horizontally into top and bottom halves.
    public func splitHorizontally() -> (NormalizedRect, NormalizedRect) {
        let halfH = height / 2.0
        let top = NormalizedRect(x: x, y: y, width: width, height: halfH).clamped()
        let bottom = NormalizedRect(x: x, y: y + halfH, width: width, height: height - halfH).clamped()
        return (top, bottom)
    }
}

/// A single snap zone within a layout.
public struct Zone: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var rect: NormalizedRect

    public init(id: UUID = UUID(), name: String = "", rect: NormalizedRect) {
        self.id = id
        self.name = name
        self.rect = rect.clamped()
    }
}

/// A named collection of snap zones assignable to a display.
public struct ZoneLayout: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var zones: [Zone]
    public var isBuiltIn: Bool

    public init(id: UUID = UUID(), name: String, zones: [Zone], isBuiltIn: Bool = false) {
        self.id = id
        self.name = name
        self.zones = zones
        self.isBuiltIn = isBuiltIn
    }
}

public enum ModifierChoice: String, Codable, CaseIterable, Identifiable, Sendable {
    case shift
    case option
    case control
    case command

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .shift: return "Shift (⇧)"
        case .option: return "Option (⌥)"
        case .control: return "Control (⌃)"
        case .command: return "Command (⌘)"
        }
    }

    public var symbol: String {
        switch self {
        case .shift: return "⇧"
        case .option: return "⌥"
        case .control: return "⌃"
        case .command: return "⌘"
        }
    }
}

/// Native macOS visual style for drag-to-snap zone overlays.
public enum OverlayStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case systemGlass
    case minimalOutline
    case vividTinted

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .systemGlass: return "System Glass"
        case .minimalOutline: return "Minimal Outline"
        case .vividTinted: return "Vivid Tinted"
        }
    }

    public var subtitle: String {
        switch self {
        case .systemGlass: return "Translucent macOS vibrancy that follows Light/Dark mode, with hairline borders"
        case .minimalOutline: return "Ultra-light frames that keep your desktop clear"
        case .vividTinted: return "High-contrast accent tiles for fast visual scanning"
        }
    }
}

/// Accent color choice for zone highlights and snap previews.
public enum OverlayAccent: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case blue
    case indigo
    case teal
    case orange
    case graphite

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System Accent"
        case .blue: return "Blue"
        case .indigo: return "Indigo"
        case .teal: return "Teal"
        case .orange: return "Orange"
        case .graphite: return "Graphite"
        }
    }
}

/// Built-in PowerToys FancyZones-inspired layout presets.
public enum BuiltInLayouts {
    public static let priorityGridID = UUID(uuidString: "11111111-1111-1111-1111-111111111101")!
    public static let twoColumnsID = UUID(uuidString: "11111111-1111-1111-1111-111111111102")!
    public static let threeColumnsID = UUID(uuidString: "11111111-1111-1111-1111-111111111103")!
    public static let twoRowsID = UUID(uuidString: "11111111-1111-1111-1111-111111111104")!
    public static let quadrantsID = UUID(uuidString: "11111111-1111-1111-1111-111111111105")!
    public static let mainAndStackID = UUID(uuidString: "11111111-1111-1111-1111-111111111106")!
    public static let tripleStackID = UUID(uuidString: "11111111-1111-1111-1111-111111111107")!

    public static var all: [ZoneLayout] {
        [
            priorityGrid,
            twoColumns,
            threeColumns,
            mainAndStack,
            quadrants,
            twoRows,
            tripleStack
        ]
    }

    public static var priorityGrid: ZoneLayout {
        ZoneLayout(
            id: priorityGridID,
            name: "Priority Grid",
            zones: [
                Zone(name: "Left", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.25, height: 1.0)),
                Zone(name: "Center", rect: NormalizedRect(x: 0.25, y: 0.0, width: 0.50, height: 1.0)),
                Zone(name: "Right", rect: NormalizedRect(x: 0.75, y: 0.0, width: 0.25, height: 1.0))
            ],
            isBuiltIn: true
        )
    }

    public static var twoColumns: ZoneLayout {
        ZoneLayout(
            id: twoColumnsID,
            name: "Columns (2)",
            zones: [
                Zone(name: "Left Half", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0)),
                Zone(name: "Right Half", rect: NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 1.0))
            ],
            isBuiltIn: true
        )
    }

    public static var threeColumns: ZoneLayout {
        let third = 1.0 / 3.0
        return ZoneLayout(
            id: threeColumnsID,
            name: "Columns (3)",
            zones: [
                Zone(name: "Left Third", rect: NormalizedRect(x: 0.0, y: 0.0, width: third, height: 1.0)),
                Zone(name: "Middle Third", rect: NormalizedRect(x: third, y: 0.0, width: third, height: 1.0)),
                Zone(name: "Right Third", rect: NormalizedRect(x: third * 2.0, y: 0.0, width: 1.0 - third * 2.0, height: 1.0))
            ],
            isBuiltIn: true
        )
    }

    public static var twoRows: ZoneLayout {
        ZoneLayout(
            id: twoRowsID,
            name: "Rows (2)",
            zones: [
                Zone(name: "Top Half", rect: NormalizedRect(x: 0.0, y: 0.0, width: 1.0, height: 0.5)),
                Zone(name: "Bottom Half", rect: NormalizedRect(x: 0.0, y: 0.5, width: 1.0, height: 0.5))
            ],
            isBuiltIn: true
        )
    }

    public static var quadrants: ZoneLayout {
        ZoneLayout(
            id: quadrantsID,
            name: "Grid (2×2)",
            zones: [
                Zone(name: "Top Left", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 0.5)),
                Zone(name: "Top Right", rect: NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 0.5)),
                Zone(name: "Bottom Left", rect: NormalizedRect(x: 0.0, y: 0.5, width: 0.5, height: 0.5)),
                Zone(name: "Bottom Right", rect: NormalizedRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
            ],
            isBuiltIn: true
        )
    }

    public static var mainAndStack: ZoneLayout {
        ZoneLayout(
            id: mainAndStackID,
            name: "Main + Stack",
            zones: [
                Zone(name: "Main", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.65, height: 1.0)),
                Zone(name: "Top Stack", rect: NormalizedRect(x: 0.65, y: 0.0, width: 0.35, height: 0.5)),
                Zone(name: "Bottom Stack", rect: NormalizedRect(x: 0.65, y: 0.5, width: 0.35, height: 0.5))
            ],
            isBuiltIn: true
        )
    }

    public static var tripleStack: ZoneLayout {
        let third = 1.0 / 3.0
        return ZoneLayout(
            id: tripleStackID,
            name: "Triple Stack",
            zones: [
                Zone(name: "Main", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.6, height: 1.0)),
                Zone(name: "Top Right", rect: NormalizedRect(x: 0.6, y: 0.0, width: 0.4, height: third)),
                Zone(name: "Mid Right", rect: NormalizedRect(x: 0.6, y: third, width: 0.4, height: third)),
                Zone(name: "Bottom Right", rect: NormalizedRect(x: 0.6, y: third * 2.0, width: 0.4, height: 1.0 - third * 2.0))
            ],
            isBuiltIn: true
        )
    }
}

/// Persisted user configuration for Zonesmith.
public struct AppConfiguration: Codable, Equatable, Sendable {
    public var layouts: [ZoneLayout]
    public var displayAssignments: [String: UUID]
    public var defaultLayoutID: UUID
    public var zoneSpacing: Double
    public var outerMargin: Double
    public var dragActivationModifier: ModifierChoice
    public var multiZoneModifier: ModifierChoice
    public var dragSnapEnabled: Bool
    public var edgeSnapEnabled: Bool
    public var hotkeysEnabled: Bool
    public var arrowKeyMode: ArrowKeyMode
    public var showZoneNumbers: Bool
    public var showZoneLabels: Bool
    public var showMenuBarIcon: Bool
    public var checkForUpdatesAutomatically: Bool
    public var hasCompletedOnboarding: Bool
    public var overlayStyle: OverlayStyle
    public var overlayAccent: OverlayAccent
    public var overlayCornerRadius: Double
    public var overlayOpacity: Double
    public var animateOverlays: Bool

    public init(
        layouts: [ZoneLayout] = BuiltInLayouts.all,
        displayAssignments: [String: UUID] = [:],
        defaultLayoutID: UUID = BuiltInLayouts.priorityGridID,
        zoneSpacing: Double = 8.0,
        outerMargin: Double = 8.0,
        dragActivationModifier: ModifierChoice = .shift,
        multiZoneModifier: ModifierChoice = .option,
        dragSnapEnabled: Bool = true,
        edgeSnapEnabled: Bool = true,
        hotkeysEnabled: Bool = true,
        arrowKeyMode: ArrowKeyMode = .standardHalves,
        showZoneNumbers: Bool = true,
        showZoneLabels: Bool = true,
        showMenuBarIcon: Bool = true,
        checkForUpdatesAutomatically: Bool = true,
        hasCompletedOnboarding: Bool = false,
        overlayStyle: OverlayStyle = .systemGlass,
        overlayAccent: OverlayAccent = .system,
        overlayCornerRadius: Double = 14.0,
        overlayOpacity: Double = 0.32,
        animateOverlays: Bool = true
    ) {
        self.layouts = layouts
        self.displayAssignments = displayAssignments
        self.defaultLayoutID = defaultLayoutID
        self.zoneSpacing = zoneSpacing
        self.outerMargin = outerMargin
        self.dragActivationModifier = dragActivationModifier
        self.multiZoneModifier = multiZoneModifier
        self.dragSnapEnabled = dragSnapEnabled
        self.edgeSnapEnabled = edgeSnapEnabled
        self.hotkeysEnabled = hotkeysEnabled
        self.arrowKeyMode = arrowKeyMode
        self.showZoneNumbers = showZoneNumbers
        self.showZoneLabels = showZoneLabels
        self.showMenuBarIcon = showMenuBarIcon
        self.checkForUpdatesAutomatically = checkForUpdatesAutomatically
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.overlayStyle = overlayStyle
        self.overlayAccent = overlayAccent
        self.overlayCornerRadius = overlayCornerRadius
        self.overlayOpacity = overlayOpacity
        self.animateOverlays = animateOverlays
    }

    private enum CodingKeys: String, CodingKey {
        case layouts, displayAssignments, defaultLayoutID, zoneSpacing, outerMargin
        case dragActivationModifier, multiZoneModifier, dragSnapEnabled, edgeSnapEnabled
        case hotkeysEnabled, arrowKeyMode, showZoneNumbers, showZoneLabels, showMenuBarIcon
        case checkForUpdatesAutomatically, hasCompletedOnboarding, overlayStyle, overlayAccent, overlayCornerRadius
        case overlayOpacity, animateOverlays
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layouts = try c.decodeIfPresent([ZoneLayout].self, forKey: .layouts) ?? BuiltInLayouts.all
        displayAssignments = try c.decodeIfPresent([String: UUID].self, forKey: .displayAssignments) ?? [:]
        defaultLayoutID = try c.decodeIfPresent(UUID.self, forKey: .defaultLayoutID) ?? BuiltInLayouts.priorityGridID
        zoneSpacing = try c.decodeIfPresent(Double.self, forKey: .zoneSpacing) ?? 8.0
        outerMargin = try c.decodeIfPresent(Double.self, forKey: .outerMargin) ?? 8.0
        dragActivationModifier = try c.decodeIfPresent(ModifierChoice.self, forKey: .dragActivationModifier) ?? .shift
        multiZoneModifier = try c.decodeIfPresent(ModifierChoice.self, forKey: .multiZoneModifier) ?? .option
        dragSnapEnabled = try c.decodeIfPresent(Bool.self, forKey: .dragSnapEnabled) ?? true
        edgeSnapEnabled = try c.decodeIfPresent(Bool.self, forKey: .edgeSnapEnabled) ?? true
        hotkeysEnabled = try c.decodeIfPresent(Bool.self, forKey: .hotkeysEnabled) ?? true
        arrowKeyMode = try c.decodeIfPresent(ArrowKeyMode.self, forKey: .arrowKeyMode) ?? .standardHalves
        showZoneNumbers = try c.decodeIfPresent(Bool.self, forKey: .showZoneNumbers) ?? true
        showZoneLabels = try c.decodeIfPresent(Bool.self, forKey: .showZoneLabels) ?? true
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? true
        checkForUpdatesAutomatically = try c.decodeIfPresent(Bool.self, forKey: .checkForUpdatesAutomatically) ?? true
        hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        overlayStyle = try c.decodeIfPresent(OverlayStyle.self, forKey: .overlayStyle) ?? .systemGlass
        overlayAccent = try c.decodeIfPresent(OverlayAccent.self, forKey: .overlayAccent) ?? .system
        overlayCornerRadius = try c.decodeIfPresent(Double.self, forKey: .overlayCornerRadius) ?? 14.0
        overlayOpacity = try c.decodeIfPresent(Double.self, forKey: .overlayOpacity) ?? 0.32
        animateOverlays = try c.decodeIfPresent(Bool.self, forKey: .animateOverlays) ?? true
    }

    public func layout(for displayKey: String) -> ZoneLayout {
        if let assignedID = displayAssignments[displayKey],
           let found = layouts.first(where: { $0.id == assignedID }) {
            return found
        }
        if let defaultLayout = layouts.first(where: { $0.id == defaultLayoutID }) {
            return defaultLayout
        }
        return layouts.first ?? BuiltInLayouts.priorityGrid
    }
}
