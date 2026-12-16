import AppKit
import ZonesmithCore
import SwiftUI

extension OverlayAccent {
    var nsColor: NSColor {
        switch self {
        case .system: return .controlAccentColor
        case .blue: return .systemBlue
        case .indigo: return .systemIndigo
        case .teal: return .systemTeal
        case .orange: return .systemOrange
        case .graphite: return .systemGray
        }
    }

    /// Uses `NSColor.controlAccentColor` for `.system` so it tracks the user's System Settings accent live,
    /// independent of any `.tint` applied to the SwiftUI hierarchy.
    var swiftUIColor: Color { Color(nsColor: nsColor) }
}

/// Native AppKit `NSVisualEffectView` wrapper providing authentic macOS vibrancy.
/// It never pins an appearance, so materials follow the system Light/Dark setting.
struct VisualEffectBlur: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    var isEmphasized: Bool = false

    init(
        material: NSVisualEffectView.Material = .popover,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
        isEmphasized: Bool = false
    ) {
        self.material = material
        self.blendingMode = blendingMode
        self.isEmphasized = isEmphasized
    }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = isEmphasized
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.isEmphasized = isEmphasized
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

// MARK: - Zone tiles

/// Reusable zone tile shared by the live screen overlay, the Settings preview and the onboarding preview.
///
/// - System Glass: adaptive vibrancy material (Light/Dark follows macOS), hairline separator border,
///   label text in the system primary color. The opacity slider controls how frosted the glass is.
/// - Minimal Outline: no fill at all, a thin frame only. Highlight adds an accent frame and a faint wash.
///   The opacity slider controls how strong the frame is.
/// - Vivid Tinted: solid accent-colored tiles with white text. The highlighted tile is near-opaque with a
///   white frame. The opacity slider controls the fill strength of the idle tiles.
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

    @Environment(\.colorScheme) private var colorScheme

    /// Slider range is 0.15…0.65; normalise to 0…1.
    private var strength: Double {
        min(1, max(0, (baseOpacity - 0.15) / 0.5))
    }

    private var accentColor: Color { accent.swiftUIColor }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }

    var body: some View {
        ZStack {
            fill
            border
            if showNumber || (showLabel && !name.isEmpty) {
                label
            }
        }
        .shadow(color: shadowColor, radius: shadowRadius, y: style == .minimalOutline ? 0 : 2)
    }

    // MARK: Fill

    @ViewBuilder
    private var fill: some View {
        switch style {
        case .systemGlass:
            ZStack {
                if isCompactPreview {
                    shape.fill(.regularMaterial)
                } else {
                    VisualEffectBlur(material: .popover, blendingMode: .behindWindow)
                        .clipShape(shape)
                }
                // Adaptive frost: window background color is light in Light mode and dark in Dark mode.
                shape.fill(Color(nsColor: .windowBackgroundColor).opacity(0.15 + strength * 0.45))
                if isHighlighted {
                    shape.fill(accentColor.opacity(0.22 + strength * 0.18))
                }
            }

        case .minimalOutline:
            if isHighlighted {
                shape.fill(accentColor.opacity(0.06 + strength * 0.08))
            } else {
                Color.clear
            }

        case .vividTinted:
            if isHighlighted {
                shape.fill(
                    LinearGradient(
                        colors: [accentColor.opacity(0.95), accentColor.opacity(0.82)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            } else {
                shape.fill(accentColor.opacity(0.30 + strength * 0.40))
            }
        }
    }

    // MARK: Border

    @ViewBuilder
    private var border: some View {
        switch style {
        case .systemGlass:
            if isHighlighted {
                shape.strokeBorder(accentColor, lineWidth: isCompactPreview ? 1.5 : 2)
            } else {
                // Hairline separator that adapts to Light/Dark.
                shape.strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                shape.inset(by: 1).strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.08 : 0.5), lineWidth: 0.5)
            }

        case .minimalOutline:
            let width: CGFloat = isHighlighted ? (isCompactPreview ? 1.5 : 2) : 1
            let color = isHighlighted ? accentColor : Color.white.opacity(0.55 + strength * 0.4)
            // A soft dark halo keeps the 1 pt frame legible on both light and dark wallpapers.
            shape.strokeBorder(Color.black.opacity(0.28), lineWidth: width + 1)
                .blur(radius: 0.6)
            shape.strokeBorder(color, lineWidth: width)

        case .vividTinted:
            shape.strokeBorder(
                Color.white.opacity(isHighlighted ? 0.95 : 0.45),
                lineWidth: isHighlighted ? (isCompactPreview ? 2 : 3) : 1
            )
        }
    }

    // MARK: Label

    private var label: some View {
        VStack(spacing: isCompactPreview ? 1 : 3) {
            if showNumber {
                Text("\(number)")
                    .font(.system(
                        size: numberSize,
                        weight: style == .minimalOutline ? .medium : (style == .vividTinted ? .heavy : .semibold),
                        design: .rounded
                    ))
                    .foregroundStyle(primaryTextColor)
            }
            if showLabel && !name.isEmpty {
                Text(name)
                    .font(.system(size: isCompactPreview ? 9 : 12, weight: .medium))
                    .foregroundStyle(secondaryTextColor)
                    .lineLimit(1)
            }
        }
        .shadow(color: textShadow, radius: style == .minimalOutline ? 2 : 0, y: 0.5)
        .padding(.horizontal, isCompactPreview ? 6 : 14)
        .padding(.vertical, isCompactPreview ? 2 : 8)
    }

    private var numberSize: CGFloat {
        switch style {
        case .systemGlass: return isCompactPreview ? 14 : 30
        case .minimalOutline: return isCompactPreview ? 12 : 22
        case .vividTinted: return isCompactPreview ? 16 : 36
        }
    }

    private var primaryTextColor: Color {
        switch style {
        case .systemGlass: return isHighlighted ? accentColor : Color.primary
        case .minimalOutline: return Color.white.opacity(isHighlighted ? 1 : 0.92)
        case .vividTinted: return .white
        }
    }

    private var secondaryTextColor: Color {
        switch style {
        case .systemGlass: return Color.secondary
        case .minimalOutline: return Color.white.opacity(0.8)
        case .vividTinted: return Color.white.opacity(0.9)
        }
    }

    private var textShadow: Color {
        switch style {
        case .systemGlass: return .clear
        case .minimalOutline: return .black.opacity(0.6)
        case .vividTinted: return .black.opacity(0.2)
        }
    }

    // MARK: Shadow

    private var shadowColor: Color {
        switch style {
        case .systemGlass: return isHighlighted ? accentColor.opacity(0.3) : .black.opacity(0.18)
        case .minimalOutline: return .clear
        case .vividTinted: return isHighlighted ? accentColor.opacity(0.55) : .black.opacity(0.2)
        }
    }

    private var shadowRadius: CGFloat {
        switch style {
        case .systemGlass: return isHighlighted ? (isCompactPreview ? 6 : 14) : 6
        case .minimalOutline: return 0
        case .vividTinted: return isHighlighted ? (isCompactPreview ? 8 : 20) : 4
        }
    }
}

/// Outline drawn around several highlighted zones when spanning with the multi-zone modifier.
struct StyledSpanOutline: View {
    let style: OverlayStyle
    let accent: OverlayAccent
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let color = accent.swiftUIColor
        switch style {
        case .systemGlass:
            shape.fill(color.opacity(0.12)).overlay(shape.strokeBorder(color, lineWidth: 3))
        case .minimalOutline:
            shape.strokeBorder(color, style: StrokeStyle(lineWidth: 2, dash: [8, 5]))
        case .vividTinted:
            shape.fill(color.opacity(0.25)).overlay(shape.strokeBorder(Color.white, lineWidth: 3.5))
        }
    }
}

/// Ghost preview shown when dragging a window to a screen edge or corner.
struct StyledSnapPreview: View {
    let title: String
    let style: OverlayStyle
    let accent: OverlayAccent
    let cornerRadius: CGFloat
    let baseOpacity: Double

    var body: some View {
        StyledZoneTileView(
            number: 0,
            name: "",
            isHighlighted: true,
            style: style,
            accent: accent,
            cornerRadius: cornerRadius,
            baseOpacity: baseOpacity,
            showNumber: false,
            showLabel: false
        )
        .overlay {
            Text(title)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(titleColor)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(titleBackground)
        }
    }

    private var titleColor: Color {
        style == .systemGlass ? .primary : .white
    }

    @ViewBuilder
    private var titleBackground: some View {
        switch style {
        case .systemGlass:
            Capsule(style: .continuous).fill(.regularMaterial)
        case .minimalOutline:
            Capsule(style: .continuous).fill(Color.black.opacity(0.45))
        case .vividTinted:
            Capsule(style: .continuous).fill(Color.black.opacity(0.22))
        }
    }
}

// MARK: - App window theming

/// Applies the selected overlay theme to the app's own windows so the choice is visible everywhere:
/// - System Glass: translucent, behind-window vibrancy that follows Light/Dark mode.
/// - Minimal Outline: the plain, opaque standard window background.
/// - Vivid Tinted: the standard window background washed with the chosen accent color.
/// Controls inside the window adopt the chosen accent via `.tint`.
struct AppThemeModifier: ViewModifier {
    enum Surface { case window, popover }

    let style: OverlayStyle
    let accent: OverlayAccent
    var surface: Surface = .window

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(style == .minimalOutline ? .automatic : .hidden)
            .tint(accent.swiftUIColor)
            .environment(\.themeAccent, accent.swiftUIColor)
            .background { AppThemeBackground(style: style, accent: accent, surface: surface).ignoresSafeArea() }
    }
}

struct AppThemeBackground: View {
    let style: OverlayStyle
    let accent: OverlayAccent
    let surface: AppThemeModifier.Surface

    var body: some View {
        switch style {
        case .systemGlass:
            if surface == .popover {
                // NSPopover already supplies the native adaptive popover material.
                Color.clear
            } else {
                VisualEffectBlur(material: .underWindowBackground, blendingMode: .behindWindow)
            }
        case .minimalOutline:
            Color(nsColor: .windowBackgroundColor)
        case .vividTinted:
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                LinearGradient(
                    colors: [accent.swiftUIColor.opacity(0.30), accent.swiftUIColor.opacity(0.12)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }
}

extension View {
    func appTheme(_ config: AppConfiguration, surface: AppThemeModifier.Surface = .window) -> some View {
        modifier(AppThemeModifier(style: config.overlayStyle, accent: config.overlayAccent, surface: surface))
    }
}

extension EnvironmentValues {
    /// The accent chosen in Zonesmith' appearance settings. Use instead of `Color.accentColor`,
    /// which ignores `.tint` and always reflects the system accent.
    var themeAccent: Color {
        get { self[ThemeAccentKey.self] }
        set { self[ThemeAccentKey.self] = newValue }
    }
}

private struct ThemeAccentKey: EnvironmentKey {
    static let defaultValue: Color = .accentColor
}
