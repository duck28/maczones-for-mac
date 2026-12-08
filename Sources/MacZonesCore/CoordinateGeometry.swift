import CoreGraphics
import Foundation

/// Converts between Cocoa global coordinates (origin bottom-left of primary screen, Y up)
/// and Quartz / Accessibility coordinates (origin top-left of primary screen, Y down).
public enum ScreenCoordinates {
    public static func cocoaPointToQuartz(_ point: CGPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    public static func quartzPointToCocoa(_ point: CGPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    public static func cocoaRectToQuartz(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: primaryScreenHeight - (rect.origin.y + rect.size.height),
            width: rect.size.width,
            height: rect.size.height
        )
    }

    public static func quartzRectToCocoa(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: primaryScreenHeight - (rect.origin.y + rect.size.height),
            width: rect.size.width,
            height: rect.size.height
        )
    }
}

/// Geometry utilities for translating normalized zones into screen frames and hit-testing cursor positions.
public enum ZoneGeometryEngine {
    private static let edgeTolerance: Double = 0.002

    /// Computes the exact frame in Quartz (top-left origin) screen coordinates for a normalized zone.
    public static func zoneRectInQuartz(
        normalized: NormalizedRect,
        visibleFrameQuartz: CGRect,
        spacing: CGFloat,
        outerMargin: CGFloat
    ) -> CGRect {
        let clamped = normalized.clamped()
        let rawX = visibleFrameQuartz.minX + CGFloat(clamped.x) * visibleFrameQuartz.width
        let rawY = visibleFrameQuartz.minY + CGFloat(clamped.y) * visibleFrameQuartz.height
        let rawW = CGFloat(clamped.width) * visibleFrameQuartz.width
        let rawH = CGFloat(clamped.height) * visibleFrameQuartz.height

        let halfSpacing = max(0, spacing / 2.0)
        let margin = max(0, outerMargin)

        let leftInset: CGFloat = clamped.minX <= edgeTolerance ? margin : halfSpacing
        let rightInset: CGFloat = clamped.maxX >= (1.0 - edgeTolerance) ? margin : halfSpacing
        let topInset: CGFloat = clamped.minY <= edgeTolerance ? margin : halfSpacing
        let bottomInset: CGFloat = clamped.maxY >= (1.0 - edgeTolerance) ? margin : halfSpacing

        let x = (rawX + leftInset).rounded()
        let y = (rawY + topInset).rounded()
        let width = max(60, (rawW - leftInset - rightInset).rounded())
        let height = max(60, (rawH - topInset - bottomInset).rounded())

        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// Computes a local top-left-origin rect inside an overlay view of `containerSize`.
    public static func zoneRectInLocalOverlay(
        normalized: NormalizedRect,
        containerSize: CGSize,
        spacing: CGFloat,
        outerMargin: CGFloat
    ) -> CGRect {
        let containerRect = CGRect(origin: .zero, size: containerSize)
        return zoneRectInQuartz(
            normalized: normalized,
            visibleFrameQuartz: containerRect,
            spacing: spacing,
            outerMargin: outerMargin
        )
    }

    /// Converts a Quartz screen point into normalized `[0, 1] x [0, 1]` coordinates relative to `visibleFrameQuartz`.
    public static func normalizedPoint(
        fromQuartzPoint point: CGPoint,
        in visibleFrameQuartz: CGRect
    ) -> CGPoint {
        guard visibleFrameQuartz.width > 0, visibleFrameQuartz.height > 0 else {
            return .zero
        }
        let nx = (point.x - visibleFrameQuartz.minX) / visibleFrameQuartz.width
        let ny = (point.y - visibleFrameQuartz.minY) / visibleFrameQuartz.height
        return CGPoint(
            x: min(1.0, max(0.0, nx)),
            y: min(1.0, max(0.0, ny))
        )
    }

    /// Returns the best matching zone index for a normalized point (smallest enclosing zone, or nearest center if in a gap).
    public static func hitTestZone(
        at normalizedPoint: CGPoint,
        in layout: ZoneLayout
    ) -> Int? {
        guard !layout.zones.isEmpty else { return nil }

        let containing = layout.zones.enumerated().filter { $0.element.rect.contains(normalizedPoint) }
        if let smallest = containing.min(by: { $0.element.rect.area < $1.element.rect.area }) {
            return smallest.offset
        }

        // Fallback to closest zone center when cursor rests in a gap between non-contiguous zones.
        return layout.zones.enumerated().min(by: { lhs, rhs in
            distanceSquared(normalizedPoint, to: lhs.element.rect) <
            distanceSquared(normalizedPoint, to: rhs.element.rect)
        })?.offset
    }

    /// Returns all zone indices covered by spanning from `anchorIndex` to `currentIndex`.
    public static func spannedZoneIndices(
        from anchorIndex: Int,
        to currentIndex: Int,
        in layout: ZoneLayout
    ) -> [Int] {
        guard layout.zones.indices.contains(anchorIndex),
              layout.zones.indices.contains(currentIndex) else {
            return []
        }
        if anchorIndex == currentIndex {
            return [anchorIndex]
        }
        let spanRect = layout.zones[anchorIndex].rect.union(with: layout.zones[currentIndex].rect)
        let matched = layout.zones.enumerated().compactMap { index, zone in
            zone.rect.intersects(spanRect) ? index : nil
        }
        return matched.isEmpty ? [anchorIndex, currentIndex] : matched
    }

    /// Computes the union normalized rect across the selected zone indices.
    public static func combinedRect(for indices: [Int], in layout: ZoneLayout) -> NormalizedRect? {
        let validZones = indices.compactMap { layout.zones.indices.contains($0) ? layout.zones[$0] : nil }
        guard let first = validZones.first else { return nil }
        return validZones.dropFirst().reduce(first.rect) { partial, zone in
            partial.union(with: zone.rect)
        }
    }

    /// Finds which zone index a window's current Quartz frame most closely matches (by IoU / center match).
    public static func matchingZoneIndex(
        forWindowQuartzFrame windowFrame: CGRect,
        in layout: ZoneLayout,
        visibleFrameQuartz: CGRect,
        spacing: CGFloat,
        outerMargin: CGFloat
    ) -> Int? {
        guard !layout.zones.isEmpty else { return nil }
        var bestIndex: Int?
        var bestScore: CGFloat = 0.0

        for (index, zone) in layout.zones.enumerated() {
            let zoneRect = zoneRectInQuartz(
                normalized: zone.rect,
                visibleFrameQuartz: visibleFrameQuartz,
                spacing: spacing,
                outerMargin: outerMargin
            )
            let intersection = windowFrame.intersection(zoneRect)
            guard !intersection.isNull else { continue }
            let interArea = intersection.width * intersection.height
            let unionArea = (windowFrame.width * windowFrame.height) + (zoneRect.width * zoneRect.height) - interArea
            let iou = unionArea > 0 ? interArea / unionArea : 0
            if iou > bestScore {
                bestScore = iou
                bestIndex = index
            }
        }

        // Only consider it "currently in a zone" if IoU is reasonably high (> 0.65).
        return bestScore >= 0.65 ? bestIndex : nil
    }

    private static func distanceSquared(_ point: CGPoint, to rect: NormalizedRect) -> Double {
        let dx = Double(point.x) - rect.midX
        let dy = Double(point.y) - rect.midY
        return dx * dx + dy * dy
    }
}
