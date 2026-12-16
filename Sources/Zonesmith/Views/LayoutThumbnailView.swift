import ZonesmithCore
import SwiftUI

/// Compact visual preview of a `ZoneLayout`.
struct LayoutThumbnailView: View {
    @Environment(\.themeAccent) private var themeAccent
    let layout: ZoneLayout
    var isSelected: Bool = false
    var showNumbers: Bool = true

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(
                                isSelected ? themeAccent : Color.primary.opacity(0.15),
                                lineWidth: isSelected ? 2 : 1
                            )
                    )

                ForEach(Array(layout.zones.enumerated()), id: \.element.id) { index, zone in
                    let rect = ZoneGeometryEngine.zoneRectInLocalOverlay(
                        normalized: zone.rect,
                        containerSize: size,
                        spacing: 3,
                        outerMargin: 4
                    )
                    // Clamp small thumbnail tiles so tiny previews never clip.
                    let tileW = max(6, CGFloat(zone.rect.width) * (size.width - 8) - 2)
                    let tileH = max(6, CGFloat(zone.rect.height) * (size.height - 8) - 2)
                    let tileX = 4 + CGFloat(zone.rect.x) * (size.width - 8) + tileW / 2 + 1
                    let tileY = 4 + CGFloat(zone.rect.y) * (size.height - 8) + tileH / 2 + 1
                    let _ = rect

                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(isSelected ? themeAccent.opacity(0.28) : Color.secondary.opacity(0.22))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .strokeBorder(
                                    isSelected ? themeAccent.opacity(0.85) : Color.secondary.opacity(0.45),
                                    lineWidth: 1
                                )
                        )
                        .overlay {
                            if showNumbers && tileW >= 14 && tileH >= 14 {
                                Text("\(index + 1)")
                                    .font(.system(size: min(10, tileH * 0.55), weight: .semibold, design: .rounded))
                                    .foregroundStyle(isSelected ? themeAccent : Color.primary.opacity(0.75))
                            }
                        }
                        .frame(width: tileW, height: tileH)
                        .position(x: tileX, y: tileY)
                }
            }
        }
    }
}
