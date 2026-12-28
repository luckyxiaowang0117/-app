import AppKit
import SwiftUI

enum MacTheme {
    static let background = dynamic(dark: 0x0B0F14, light: 0xF3F5F8)
    static let sidebarBackground = dynamic(dark: 0x10161F, light: 0xE8EEF5)
    static let cardBackground = dynamic(dark: 0x121821, light: 0xFFFFFF)
    static let subtleBackground = dynamic(dark: 0x18202C, light: 0xEDF1F5)

    static let textPrimary = dynamic(dark: 0xF1F5F9, light: 0x0F172A)
    static let textSecondary = dynamic(dark: 0x9FB0C4, light: 0x475569)
    static let textMuted = dynamic(dark: 0x78899E, light: 0x64748B)

    static let border = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.085)
            : NSColor(srgbRed: 15/255, green: 23/255, blue: 42/255, alpha: 0.085)
    })

    static let accent = dynamic(dark: 0x2DD4BF, light: 0x0F766E)
    static let accentText = dynamic(dark: 0x042F2E, light: 0xFFFFFF)
    static let accentSoft = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 45/255, green: 212/255, blue: 191/255, alpha: 0.14)
            : NSColor(srgbRed: 15/255, green: 118/255, blue: 110/255, alpha: 0.10)
    })

    static let online = dynamic(dark: 0x22C55E, light: 0x16A34A)
    static let onlineSoft = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 34/255, green: 197/255, blue: 94/255, alpha: 0.15)
            : NSColor(srgbRed: 22/255, green: 163/255, blue: 74/255, alpha: 0.12)
    })
    static let offline = dynamic(dark: 0x64748B, light: 0x94A3B8)

    static let warning = dynamic(dark: 0xF59E0B, light: 0xB45309)
    static let warningSoft = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 245/255, green: 158/255, blue: 11/255, alpha: 0.15)
            : NSColor(srgbRed: 217/255, green: 119/255, blue: 6/255, alpha: 0.12)
    })

    static let danger = dynamic(dark: 0xEF4444, light: 0xDC2626)
    static let dangerSoft = Color(nsColor: NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 239/255, green: 68/255, blue: 68/255, alpha: 0.15)
            : NSColor(srgbRed: 220/255, green: 38/255, blue: 38/255, alpha: 0.11)
    })

    /// 菜单栏状态色：正常绿色，预警琥珀色，告急红色
    static func menuBarStatusColor(usedPercentage: Double) -> NSColor {
        if usedPercentage >= 95 { return NSColor(srgbRed: 0.937, green: 0.267, blue: 0.267, alpha: 1) }
        if usedPercentage >= 80 { return NSColor(srgbRed: 0.961, green: 0.620, blue: 0.043, alpha: 1) }
        return NSColor(srgbRed: 0.133, green: 0.773, blue: 0.369, alpha: 1)
    }

    static func barTint(for pct: Double) -> Color {
        if pct >= 95 { return danger }
        if pct >= 80 { return warning }
        return accent
    }

    static func barGradient(for pct: Double) -> LinearGradient {
        if pct >= 95 {
            return LinearGradient(colors: [Color(hex: 0xDC2626), Color(hex: 0xEF4444)], startPoint: .leading, endPoint: .trailing)
        }
        if pct >= 80 {
            return LinearGradient(colors: [Color(hex: 0xD97706), Color(hex: 0xF59E0B)], startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(colors: [Color(hex: 0x0D9488), Color(hex: 0x2DD4BF)], startPoint: .leading, endPoint: .trailing)
    }

    private static func dynamic(dark: UInt32, light: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { app in
            app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

struct MacBadge: View {
    let text: String
    var fg: Color = MacTheme.textSecondary
    var bg: Color = MacTheme.subtleBackground

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }
}

struct MacProgressBar: View {
    let percentage: Double
    var height: CGFloat = 7
    private var clamped: Double { min(100, max(0, percentage)) }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(MacTheme.subtleBackground)
                if clamped > 0 {
                    Capsule()
                        .fill(MacTheme.barGradient(for: clamped))
                        .frame(width: max(geo.size.width * clamped / 100, height))
                        .animation(.easeOut(duration: 0.3), value: clamped)
                }
            }
        }
        .frame(height: height)
    }
}

struct MacCardModifier: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(MacTheme.cardBackground))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(MacTheme.border, lineWidth: 1))
    }
}

extension View {
    func macCard(padding: CGFloat = 16, radius: CGFloat = 14) -> some View {
        modifier(MacCardModifier(padding: padding, radius: radius))
    }
}
