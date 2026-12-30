import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    @EnvironmentObject private var appState: MacAppState
    @ObservedObject var statsVM: MacStatsViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            // 顶部标题栏
            HStack {
                HStack(spacing: 7) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(MacTheme.accentSoft).frame(width: 22, height: 22)
                        Image(systemName: "waveform.path.ecg").font(.caption.weight(.bold)).foregroundStyle(MacTheme.accent)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("节点流量统计").font(.subheadline.weight(.bold)).foregroundStyle(MacTheme.textPrimary)
                        Text(appState.route == .main ? "快捷面板 · 5 分钟自动同步" : "请先打开主窗口登录")
                            .font(.caption2).foregroundStyle(MacTheme.textMuted)
                    }
                }
                Spacer()
                if appState.route == .main {
                    Button {
                        Task { await statsVM.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(statsVM.isLoading)
                }
            }
            .padding(14)

            Divider().overlay(MacTheme.border)

            if appState.route == .main, let stats = statsVM.stats {
                VStack(spacing: 9) {
                    ForEach(stats.orderedPools, id: \.key) { item in
                        compactPoolCard(item.pool, todayGB: stats.summaries?[item.key]?.todayGB)
                    }
                }
                .padding(12)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "person.crop.circle").font(.title2).foregroundStyle(MacTheme.textMuted)
                    Text(appState.route == .main ? "正在加载流量数据…" : "点击下方按钮打开主窗口登录")
                        .font(.caption).foregroundStyle(MacTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
            }

            Divider().overlay(MacTheme.border)

            // 底部快捷操作栏
            HStack {
                Button("打开主窗口") {
                    appState.bringMainWindowToFront(openWindow: openWindow)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Spacer()

                if let summary = statsVM.stats?.summary {
                    HStack(spacing: 4) {
                        Circle().fill(MacTheme.online).frame(width: 6, height: 6)
                        Text("在线 \(summary.onlineDevices)/\(summary.totalDevices)")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(MacTheme.textSecondary)
                    }
                }

                Button("退出") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(width: 344)
        .background(MacTheme.background)
    }

    private func compactPoolCard(_ pool: PoolInfo, todayGB: Double?) -> some View {
        let pct = pool.usagePercentage
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(pool.shortLabel).font(.caption.weight(.semibold)).foregroundStyle(MacTheme.textPrimary)
                Spacer()
                MacBadge(
                    text: pool.throttled == true ? "已限速 · \(Formatting.percent(pct))" : Formatting.percent(pct),
                    fg: MacTheme.barTint(for: pct),
                    bg: pct >= 95 ? MacTheme.dangerSoft : (pct >= 80 ? MacTheme.warningSoft : MacTheme.accentSoft)
                )
                .monospacedDigit()
            }

            HStack(alignment: .firstTextBaseline) {
                Text(Formatting.gbNumber(pool.usedGB))
                    .font(.system(size: 16, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(MacTheme.textPrimary)
                Text("/ \(Formatting.poolTotalGB(pool.totalGB))")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(MacTheme.textMuted)
                Spacer()
                if let todayGB {
                    Text("今日 \(Formatting.gb(todayGB))")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(MacTheme.textSecondary)
                }
            }

            MacProgressBar(percentage: pct, height: 5.5)

            HStack {
                if let bal = pool.balance {
                    Text("余额 \(Formatting.usd(bal))")
                        .font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textSecondary)
                } else {
                    Text("剩 \(Formatting.gb(pool.remainingGB))")
                        .font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                }
                Spacer()
                Text("\(pool.daysLeft)天后重置")
                    .font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textMuted)
            }
        }
        .macCard(padding: 10, radius: 11)
    }
}
