import AppKit
import MacZonesCore
import SwiftUI

extension OverlayAccent {
    var swiftUIColor: Color {
        switch self {
        case .system: return Color.accentColor
        case .blue: return Color(nsColor: .systemBlue)
        case .indigo: return Color(nsColor: .systemIndigo)
        case .teal: return Color(nsColor: .systemTeal)
        case .orange: return Color(nsColor: .systemOrange)
        case .graphite: return Color(nsColor: .systemGray)
        }
    }
}

/// Native AppKit `NSVisualEffectView` wrapper providing authentic macOS vibrancy behind zone tiles.
struct VisualEffectBlur: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    ) {
        self.material = material
        self.blendingMode = blendingMode
    }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

/// Native macOS HIG keycap badge for displaying keyboard shortcuts cleanly.
struct KeycapPill: View {
    let keys: String

    var body: some View {
        Text(keys)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.primary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                    )
                    .shadow(color: .black.opacity(0.06), radius: 1, y: 0.5)
            )
    }
}

/// Reusable zone tile visual shared between live screen overlays and Settings appearance previews.
struct StyledZoneTileView: View {
    let number: Int
    let name: String
    let isHighlighted: Bool
    let style: OverlayStyle
    let accent: OverlayAccent
    let cornerRadius: CGFloat
    let baseOpacity: Double
    let showNumber: Bool
    let showLabel: Bool
    var isCompactPreview: Bool = false

    private var accentColor: Color {
        accent.swiftUIColor
    }

    var body: some View {
        let clampedOpacity = min(0.7, max(0.12, baseOpacity))
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            switch style {
            case .systemGlass:
                if !isCompactPreview {
                    VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow)
                        .clipShape(shape)
                        .opacity(isHighlighted ? 0.92 : max(0.55, clampedOpacity + 0.35))
                } else {
                    shape.fill(.ultraThinMaterial)
                }

                shape.fill(
                    isHighlighted
                        ? accentColor.opacity(min(0.42, clampedOpacity + 0.14))
                        : Color.black.opacity(clampedOpacity * 0.45)
                )

            case .minimalOutline:
                shape.fill(
                    isHighlighted
                        ? accentColor.opacity(min(0.24, clampedOpacity * 0.65))
                        : Color.black.opacity(clampedOpacity * 0.16)
                )

            case .vividTinted:
                shape.fill(
                    isHighlighted
                        ? accentColor.opacity(min(0.58, clampedOpacity + 0.24))
                        : accentColor.opacity(clampedOpacity * 0.28)
                )
            }

            shape.strokeBorder(borderColor, lineWidth: isHighlighted ? (isCompactPreview ? 2 : 2.75) : 1.0)

            if showNumber || (showLabel && !name.isEmpty) {
                VStack(spacing: isCompactPreview ? 1 : 3) {
                    if showNumber {
                        Text("\(number)")
                            .font(.system(
                                size: isCompactPreview ? 14 : 28,
                                weight: .semibold,
                                design: .rounded
                            ))
                            .foregroundStyle(.white)
                    }
                    if showLabel && !name.isEmpty {
                        Text(name)
                            .font(.system(size: isCompactPreview ? 9 : 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, isCompactPreview ? 7 : 14)
                .padding(.vertical, isCompactPreview ? 3 : 8)
                .background(
                    RoundedRectangle(cornerRadius: isCompactPreview ? 6 : 10, style: .continuous)
                        .fill(isHighlighted ? accentColor.opacity(0.9) : Color.black.opacity(0.38))
                        .overlay(
                            RoundedRectangle(cornerRadius: isCompactPreview ? 6 : 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                        )
                )
            }
        }
        .shadow(
            color: isHighlighted ? accentColor.opacity(0.28) : Color.black.opacity(0.14),
            radius: isHighlighted ? (isCompactPreview ? 6 : 14) : 4,
            y: 2
        )
    }

    private var borderColor: Color {
        if isHighlighted {
            return accentColor.opacity(0.95)
        }
        switch style {
        case .systemGlass:
            return Color.white.opacity(0.32)
        case .minimalOutline:
            return Color.white.opacity(0.55)
        case .vividTinted:
            return accentColor.opacity(0.5)
        }
    }
}
