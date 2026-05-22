import SwiftUI
import UIKit

public enum PSGPalette {
    /// Bright aqua from the icon glow. Used for primary controls so it stays visible on dark backgrounds.
    public static let aqua = Color(red: 0.12, green: 0.76, blue: 0.86)
    /// Teal glow sampled from the icon background and shield highlight.
    public static let mint = Color(red: 0.38, green: 0.86, blue: 0.78)
    /// Warm warning tone derived from the icon's golden star.
    public static let coral = Color(red: 0.95, green: 0.57, blue: 0.26)
    /// Frosted photo-card blue from the stacked image highlights.
    public static let violet = Color(red: 0.54, green: 0.78, blue: 0.96)
    /// Star gold from the icon sparkle.
    public static let amber = Color(red: 1.00, green: 0.78, blue: 0.34)
    public static let primaryAction = Color(red: 0.42, green: 0.86, blue: 0.78)
    public static let secondaryAction = Color(red: 0.62, green: 0.82, blue: 0.98)
    /// Adaptive ink: dark in light mode, icy in dark mode.
    public static let ink = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.90, green: 0.98, blue: 1.00, alpha: 1)
            : UIColor(red: 0.02, green: 0.14, blue: 0.22, alpha: 1)
    })
    public static let ice = Color(red: 0.88, green: 0.97, blue: 1.00)
}

public struct ColorfulAppBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        ZStack {
            LinearGradient(
                colors: gradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Rectangle()
                .fill(.ultraThinMaterial)
                .opacity(colorScheme == .dark ? 0.22 : 0.34)
        }
        .ignoresSafeArea()
    }

    private var gradientColors: [Color] {
        if colorScheme == .dark {
            return [
                PSGPalette.mint.opacity(0.26),
                PSGPalette.aqua.opacity(0.22),
                PSGPalette.violet.opacity(0.16),
                PSGPalette.amber.opacity(0.08),
                Color(red: 0.02, green: 0.08, blue: 0.10).opacity(0.92)
            ]
        }
        return [
            PSGPalette.mint.opacity(0.34),
            PSGPalette.ice.opacity(0.72),
            PSGPalette.violet.opacity(0.28),
            PSGPalette.aqua.opacity(0.22),
            Color(.systemBackground).opacity(0.94)
        ]
    }
}

public struct LiquidGlassModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    let tint: Color
    let materialOpacity: Double

    public func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: fillColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: strokeColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
            }
            .shadow(color: tint.opacity(0.16), radius: 18, x: 0, y: 10)
            .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
    }

    private var fillColors: [Color] {
        if colorScheme == .dark {
            return [
                Color(red: 0.08, green: 0.16, blue: 0.17).opacity(0.78),
                tint.opacity(0.18),
                PSGPalette.ice.opacity(0.10)
            ]
        }
        return [
            PSGPalette.ice.opacity(materialOpacity + 0.18),
            tint.opacity(0.18),
            Color.white.opacity(0.16)
        ]
    }

    private var strokeColors: [Color] {
        if colorScheme == .dark {
            return [
                PSGPalette.ice.opacity(0.58),
                tint.opacity(0.72),
                Color.white.opacity(0.18)
            ]
        }
        return [
            PSGPalette.ice.opacity(0.82),
            tint.opacity(0.44),
            Color.white.opacity(0.16)
        ]
    }
}

public struct ColorfulIconBadge: View {
    let icon: String
    let tint: Color

    public init(icon: String, tint: Color) {
        self.icon = icon
        self.tint = tint
    }

    public var body: some View {
        Image(systemName: icon)
            .font(.headline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(
                LinearGradient(
                    colors: [tint.opacity(0.95), PSGPalette.ice.opacity(0.42), tint.opacity(0.72)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(0.35), lineWidth: 1)
            }
    }
}

public extension View {
    func liquidGlass(tint: Color = PSGPalette.aqua, materialOpacity: Double = 0.38) -> some View {
        modifier(LiquidGlassModifier(tint: tint, materialOpacity: materialOpacity))
    }
}
