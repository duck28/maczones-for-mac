import CoreGraphics
import Foundation

/// Standard Magnet-style window snap targets independent of custom FancyZones layouts.
public enum StandardSnapAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case leftHalf
    case rightHalf
    case topHalf
    case bottomHalf
    case topLeftQuarter
    case topRightQuarter
    case bottomLeftQuarter
    case bottomRightQuarter
    case leftThird
    case centerThird
    case rightThird
    case firstTwoThirds
    case lastTwoThirds
    case center
    case maximize

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .topHalf: return "Top Half"
        case .bottomHalf: return "Bottom Half"
        case .topLeftQuarter: return "Top Left"
        case .topRightQuarter: return "Top Right"
        case .bottomLeftQuarter: return "Bottom Left"
        case .bottomRightQuarter: return "Bottom Right"
        case .leftThird: return "Left Third"
        case .centerThird: return "Center Third"
        case .rightThird: return "Right Third"
        case .firstTwoThirds: return "First Two Thirds"
        case .lastTwoThirds: return "Last Two Thirds"
        case .center: return "Center"
        case .maximize: return "Maximize"
        }
    }

    public var shortcutLabel: String {
        switch self {
        case .leftHalf: return "⌃⌥←"
        case .rightHalf: return "⌃⌥→"
        case .topHalf: return "⌃⌥↑"
        case .bottomHalf: return "⌃⌥↓"
        case .topLeftQuarter: return "⌃⌥U"
        case .topRightQuarter: return "⌃⌥I"
        case .bottomLeftQuarter: return "⌃⌥J"
        case .bottomRightQuarter: return "⌃⌥K"
        case .leftThird: return "⌃⌥D"
        case .centerThird: return "⌃⌥F"
        case .rightThird: return "⌃⌥G"
        case .firstTwoThirds: return "⌃⌥E"
        case .lastTwoThirds: return "⌃⌥T"
        case .center: return "⌃⌥C"
        case .maximize: return "⌃⌥⏎"
        }
    }

    public var normalizedRect: NormalizedRect {
        let third = 1.0 / 3.0
        switch self {
        case .leftHalf:
            return NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0)
        case .rightHalf:
            return NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 1.0)
        case .topHalf:
            return NormalizedRect(x: 0.0, y: 0.0, width: 1.0, height: 0.5)
        case .bottomHalf:
            return NormalizedRect(x: 0.0, y: 0.5, width: 1.0, height: 0.5)
        case .topLeftQuarter:
            return NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 0.5)
        case .topRightQuarter:
            return NormalizedRect(x: 0.5, y: 0.0, width: 0.5, height: 0.5)
        case .bottomLeftQuarter:
            return NormalizedRect(x: 0.0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRightQuarter:
            return NormalizedRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .leftThird:
            return NormalizedRect(x: 0.0, y: 0.0, width: third, height: 1.0)
        case .centerThird:
            return NormalizedRect(x: third, y: 0.0, width: third, height: 1.0)
        case .rightThird:
            return NormalizedRect(x: third * 2.0, y: 0.0, width: 1.0 - third * 2.0, height: 1.0)
        case .firstTwoThirds:
            return NormalizedRect(x: 0.0, y: 0.0, width: third * 2.0, height: 1.0)
        case .lastTwoThirds:
            return NormalizedRect(x: third, y: 0.0, width: 1.0 - third, height: 1.0)
        case .center:
            return NormalizedRect(x: 0.15, y: 0.1, width: 0.7, height: 0.8)
        case .maximize:
            return NormalizedRect(x: 0.0, y: 0.0, width: 1.0, height: 1.0)
        }
    }
}

/// Controls what `⌃⌥←/→/↑/↓` does when global shortcuts are enabled.
public enum ArrowKeyMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case standardHalves
    case cycleZones

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .standardHalves: return "Standard Halves (Magnet-style)"
        case .cycleZones: return "Cycle Zones & Displays (FancyZones)"
        }
    }
}

/// Detects Magnet-style screen-edge and corner snap targets while dragging a window without modifier keys.
public enum EdgeSnapDetector {
    /// Returns a `StandardSnapAction` when `quartzPoint` is near a display's edge or corner.
    /// Uses `frameQuartz` (full display bounds including Menu Bar & Dock) for containment so
    /// dragging into the Menu Bar or Dock still triggers top/bottom/corner snaps reliably.
    public static func detect(
        quartzPoint: CGPoint,
        in visibleFrameQuartz: CGRect,
        fullFrameQuartz: CGRect? = nil,
        edgeThreshold: CGFloat = 20,
        cornerSize: CGFloat = 110
    ) -> StandardSnapAction? {
        let displayBounds = (fullFrameQuartz ?? visibleFrameQuartz).insetBy(dx: -16, dy: -16)
        guard displayBounds.contains(quartzPoint) else { return nil }

        let distLeft = quartzPoint.x - visibleFrameQuartz.minX
        let distRight = visibleFrameQuartz.maxX - quartzPoint.x
        let distTop = quartzPoint.y - visibleFrameQuartz.minY
        let distBottom = visibleFrameQuartz.maxY - quartzPoint.y

        let nearLeft = distLeft <= edgeThreshold
        let nearRight = distRight <= edgeThreshold
        let nearTop = distTop <= edgeThreshold
        let nearBottom = distBottom <= edgeThreshold

        guard nearLeft || nearRight || nearTop || nearBottom else {
            return nil
        }

        let inTopCornerBand = distTop <= cornerSize
        let inBottomCornerBand = distBottom <= cornerSize
        let inLeftCornerBand = distLeft <= cornerSize
        let inRightCornerBand = distRight <= cornerSize

        // Corner quadrants take priority over side edges.
        if (nearLeft && inTopCornerBand) || (nearTop && inLeftCornerBand) {
            return .topLeftQuarter
        }
        if (nearRight && inTopCornerBand) || (nearTop && inRightCornerBand) {
            return .topRightQuarter
        }
        if (nearLeft && inBottomCornerBand) || (nearBottom && inLeftCornerBand) {
            return .bottomLeftQuarter
        }
        if (nearRight && inBottomCornerBand) || (nearBottom && inRightCornerBand) {
            return .bottomRightQuarter
        }

        // Pure screen edges.
        if nearTop {
            return .maximize
        }
        if nearLeft {
            return .leftHalf
        }
        if nearRight {
            return .rightHalf
        }
        if nearBottom {
            let relX = (quartzPoint.x - visibleFrameQuartz.minX) / max(1, visibleFrameQuartz.width)
            if relX < (1.0 / 3.0) {
                return .leftThird
            } else if relX > (2.0 / 3.0) {
                return .rightThird
            } else {
                return .centerThird
            }
        }

        return nil
    }
}
