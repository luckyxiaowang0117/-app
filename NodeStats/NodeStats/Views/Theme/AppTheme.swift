import SwiftUI
import UIKit

enum AppTheme {
    // 动态深浅色 Token（严格对齐网页版 index.html）
    static let background = dynamic(dark: 0x0B0F14, light: 0xF3F5F8)
    static let cardBackground = dynamic(dark: 0x121821, light: 0xFFFFFF)
    static let subtleBackground = dynamic(dark: 0x18202C, light: 0xEDF1F5)
    static let hoverBackground = dynamic(dark: 0x202A38, light: 0xE2E8F0)

    static let textPrimary = dynamic(dark: 0xF1F5F9, light: 0x0F172A)
    static let textSecondary = dynamic(dark: 0x9FB0C4, light: 0x475569)
    static let textMuted = dynamic(dark: 0x78899E, light: 0x64748B)

    static let border = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: 0.08)
            : UIColor(red: 15/255, green: 23/255, blue: 42/255, alpha: 0.08)
    })

    static let borderStrong = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: 0.15)
            : UIColor(red: 15/255, green: 23/255, blue: 42/255, alpha: 0.16)
    })

    static let accent = dynamic(dark: 0x2DD4BF, light: 0x0F766E)
    static let accentText = dynamic(dark: 0x042F2E, light: 0xFFFFFF)
    static let accentSoft = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 45/255, green: 212/255, blue: 191/255, alpha: 0.14)
            : UIColor(red: 15/255, green: 118/255, blue: 110/255, alpha: 0.10)
    })

    static let online = dynamic(dark: 0x22C55E, light: 0x16A34A)
    static let onlineSoft = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 34/255, green: 197/255, blue: 94/255, alpha: 0.14)
            : UIColor(red: 22/255, green: 163/255, blue: 74/255, alpha: 0.12)
    })
    static let offline = dynamic(dark: 0x64748B, light: 0x94A3B8)

    static let warning = dynamic(dark: 0xF59E0B, light: 0xB45309)
    static let warningSoft = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 245/255, green: 158/255, blue: 11/255, alpha: 0.14)
            : UIColor(red: 217/255, green: 119/255, blue: 6/255, alpha: 0.12)
    })

    static let danger = dynamic(dark: 0xEF4444, light: 0xDC2626)
    static let dangerSoft = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 239/255, green: 68/255, blue: 68/255, alpha: 0.14)
            : UIColor(red: 220/255, green: 38/255, blue: 38/255, alpha: 0.10)
    })

    static let cardRadius: CGFloat = 18
    static let innerRadius: CGFloat = 12
    static let controlRadius: CGFloat = 10

    static func barGradient(for percentage: Double) -> LinearGradient {
        if percentage >= 95 {
            return LinearGradient(
                colors: [Color(hex: 0xDC2626), Color(hex: 0xEF4444)],
                startPoint: .leading,
                endPoint: .trailing
            )
        } else if percentage >= 80 {
            return LinearGradient(
                colors: [Color(hex: 0xD97706), Color(hex: 0xF59E0B)],
                startPoint: .leading,
                endPoint: .trailing
            )
        } else {
            return LinearGradient(
                colors: [Color(hex: 0x0D9488), Color(hex: 0x2DD4BF)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }

    static func barTint(for percentage: Double) -> Color {
        if percentage >= 95 { return danger }
        if percentage >= 80 { return warning }
        return accent
    }

    private static func dynamic(dark: UInt32, light: UInt32) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}

struct TelemetryCardModifier: ViewModifier {
    var cornerRadius: CGFloat = AppTheme.cardRadius
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(AppTheme.cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(AppTheme.border, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 4)
    }
}

extension View {
    func telemetryCard(cornerRadius: CGFloat = AppTheme.cardRadius, padding: CGFloat = 16) -> some View {
        modifier(TelemetryCardModifier(cornerRadius: cornerRadius, padding: padding))
    }
}

struct StatusBadge: View {
    let text: String
    var foreground: Color = AppTheme.textSecondary
    var background: Color = AppTheme.subtleBackground

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(background))
            .lineLimit(1)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var isDestructive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isDestructive ? Color.white : AppTheme.accentText)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 46)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                    .fill(isDestructive ? AppTheme.danger : AppTheme.accent)
            )
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct ProgressBarTrack: View {
    let percentage: Double
    var height: CGFloat = 8
    var forceMuted: Bool = false

    private var clamped: Double {
        min(100, max(0, percentage))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(AppTheme.subtleBackground)
                if clamped > 0 {
                    Capsule()
                        .fill(
                            forceMuted
                                ? LinearGradient(colors: [AppTheme.offline, AppTheme.offline], startPoint: .leading, endPoint: .trailing)
                                : AppTheme.barGradient(for: clamped)
                        )
                        .frame(width: max(geo.size.width * clamped / 100, height))
                        .animation(.spring(response: 0.45, dampingFraction: 0.86), value: clamped)
                }
            }
        }
        .frame(height: height)
    }
}
