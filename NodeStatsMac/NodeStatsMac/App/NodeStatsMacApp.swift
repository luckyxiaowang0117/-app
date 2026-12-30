import AppKit
import SwiftUI

@main
struct NodeStatsMacApp: App {
    @StateObject private var appState = MacAppState()

    var body: some Scene {
        Window("节点流量统计", id: "main") {
            MacRootView()
                .environmentObject(appState)
                .frame(minWidth: 1120, minHeight: 720)
                .tint(MacTheme.accent)
                .onAppear { appState.applySystemAppearance() }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1180, height: 760)

        MenuBarExtra {
            MenuBarPopoverView(statsVM: appState.statsVM)
                .environmentObject(appState)
                .tint(MacTheme.accent)
                .onAppear { appState.applySystemAppearance() }
        } label: {
            MenuBarStatusLabel(statsVM: appState.statsVM)
                .environmentObject(appState)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarStatusLabel: View {
    @EnvironmentObject private var appState: MacAppState
    @ObservedObject var statsVM: MacStatsViewModel

    private var mainPool: PoolInfo? {
        statsVM.stats?.mainPool
    }

    var body: some View {
        switch appState.menuBarStyle {
        case .iconOnly:
            Image(systemName: "waveform.path.ecg")
        case .iconAndRemainingPercent:
            if let main = mainPool {
                let pct = main.usagePercentage
                let remain = main.remainingPercentage
                let color = MacTheme.menuBarStatusColor(usedPercentage: pct)
                Image(nsImage: makeBadgeImage(text: String(format: "%.1f%%", remain), color: color))
            } else {
                Image(systemName: "waveform.path.ecg")
            }
        case .dualLine:
            if let main = mainPool {
                let remain = main.remainingPercentage
                let today = statsVM.stats?.summaries?["main"]?.todayGB ?? 0
                let color = MacTheme.menuBarStatusColor(usedPercentage: main.usagePercentage)
                Image(nsImage: makeDualLineImage(
                    top: String(format: "余 %.1f%%", remain),
                    bottom: String(format: "今 %.2fG", today),
                    color: color
                ))
            } else {
                Image(systemName: "waveform.path.ecg")
            }
        }
    }

    /// 用 NSImage 绘制彩色等宽数值图标，确保 macOS 菜单栏真实显示绿色/琥珀/红色
    private func makeBadgeImage(text: String, color: NSColor) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let textSize = (text as NSString).size(withAttributes: attrs)
        let iconSize: CGFloat = 14
        let gap: CGFloat = 4
        let totalWidth = ceil(iconSize + gap + textSize.width + 2)
        let height: CGFloat = 18

        let img = NSImage(size: NSSize(width: totalWidth, height: height))
        img.lockFocus()

        if let sym = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: nil) {
            let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
                .applying(.init(paletteColors: [color]))
            let tinted = sym.withSymbolConfiguration(cfg) ?? sym
            let y = (height - iconSize) / 2
            tinted.draw(in: NSRect(x: 0, y: y, width: iconSize, height: iconSize))
        }

        let textY = (height - textSize.height) / 2
        (text as NSString).draw(at: NSPoint(x: iconSize + gap, y: textY), withAttributes: attrs)

        img.unlockFocus()
        img.isTemplate = false
        return img
    }

    private func makeDualLineImage(top: String, bottom: String, color: NSColor) -> NSImage {
        let topFont = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .semibold)
        let botFont = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .medium)
        let topAttrs: [NSAttributedString.Key: Any] = [.font: topFont, .foregroundColor: color]
        let botAttrs: [NSAttributedString.Key: Any] = [.font: botFont, .foregroundColor: NSColor.labelColor.withAlphaComponent(0.85)]

        let tSize = (top as NSString).size(withAttributes: topAttrs)
        let bSize = (bottom as NSString).size(withAttributes: botAttrs)
        let textWidth = max(tSize.width, bSize.width)
        let iconSize: CGFloat = 13
        let gap: CGFloat = 4
        let totalWidth = ceil(iconSize + gap + textWidth + 2)
        let height: CGFloat = 20

        let img = NSImage(size: NSSize(width: totalWidth, height: height))
        img.lockFocus()

        if let sym = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: nil) {
            let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
                .applying(.init(paletteColors: [color]))
            let tinted = sym.withSymbolConfiguration(cfg) ?? sym
            tinted.draw(in: NSRect(x: 0, y: (height - iconSize) / 2, width: iconSize, height: iconSize))
        }

        (top as NSString).draw(at: NSPoint(x: iconSize + gap, y: 10), withAttributes: topAttrs)
        (bottom as NSString).draw(at: NSPoint(x: iconSize + gap, y: 0.5), withAttributes: botAttrs)

        img.unlockFocus()
        img.isTemplate = false
        return img
    }
}
