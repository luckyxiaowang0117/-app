import SwiftUI

struct TrafficOverviewView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var statsVM: StatsViewModel

    @State private var calibratingPool: PoolInfo?

    private var isAdmin: Bool {
        appState.user?.isAdmin == true
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // 月份切换工具栏
                    monthToolbar

                    if statsVM.isLoading && statsVM.stats == nil {
                        loadingPlaceholder
                    } else if let error = statsVM.errorMessage, statsVM.stats == nil {
                        ErrorStateCard(message: error) {
                            Task { await statsVM.loadInitial() }
                        }
                    } else if let stats = statsVM.stats {
                        if let error = statsVM.errorMessage {
                            inlineErrorBanner("刷新失败：\(error)")
                        }

                        // 三张独立流量池卡片（绝不相加）
                        ForEach(stats.orderedPools, id: \.key) { item in
                            PoolCardView(
                                pool: item.pool,
                                todayGB: stats.summaries?[item.key]?.todayGB,
                                isHistorical: statsVM.isHistoricalMonth,
                                isAdmin: isAdmin,
                                onCalibrate: isAdmin ? { calibratingPool = item.pool } : nil
                            )
                        }

                        // 在线设备概览小卡片
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("在线设备")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(AppTheme.textSecondary)
                                HStack(alignment: .firstTextBaseline, spacing: 4) {
                                    Text("\(stats.summary.onlineDevices)")
                                        .font(.title2.weight(.bold))
                                        .foregroundStyle(AppTheme.textPrimary)
                                        .monospacedDigit()
                                    Text("/ \(stats.summary.totalDevices) 台")
                                        .font(.subheadline)
                                        .foregroundStyle(AppTheme.textSecondary)
                                        .monospacedDigit()
                                }
                            }
                            Spacer()
                            Text(statsVM.isHistoricalMonth ? "历史月份不统计在线" : "2 分钟内活跃")
                                .font(.caption)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        .telemetryCard(padding: 16)

                        // 更新时间脚注
                        Text("数据更新于 \(Formatting.relativeTime(stats.updatedAt))（\(Formatting.clockTime(stats.updatedAt))）· 三池独立统计，互不相加")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                            .padding(.bottom, 12)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .refreshable {
                await statsVM.refresh()
            }
            .navigationTitle("节点流量统计")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await statsVM.refresh() }
                    } label: {
                        if statsVM.isLoading {
                            ProgressView()
                                .tint(AppTheme.accent)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(statsVM.isLoading)
                    .accessibilityLabel("刷新")
                }
            }
            .sheet(item: $calibratingPool) { pool in
                SetPoolUsedSheet(
                    pool: pool,
                    month: statsVM.selectedMonth
                ) { usedGB in
                    try await statsVM.setPoolUsed(server: pool.server, month: statsVM.selectedMonth, usedGB: usedGB)
                    appState.showToast("实际用量已校准", kind: .success)
                }
            }
        }
    }

    private var monthToolbar: some View {
        HStack(spacing: 10) {
            if !statsVM.months.isEmpty {
                Menu {
                    ForEach(Array(statsVM.months.enumerated()), id: \.element) { idx, ym in
                        Button {
                            guard ym != statsVM.selectedMonth else { return }
                            Task { await statsVM.refresh(month: ym) }
                        } label: {
                            HStack {
                                Text(Formatting.monthLabel(ym, isCurrent: idx == 0))
                                if ym == statsVM.selectedMonth {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                            .font(.caption.weight(.semibold))
                        Text(Formatting.monthLabel(statsVM.selectedMonth, isCurrent: statsVM.selectedMonth == statsVM.months.first))
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                    .foregroundStyle(AppTheme.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                            .fill(AppTheme.cardBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                            .strokeBorder(AppTheme.border, lineWidth: 1)
                    )
                }
                .disabled(statsVM.isLoading)
            }

            if statsVM.isHistoricalMonth {
                StatusBadge(text: "历史月份")
            }

            Spacer()

            if let role = appState.user {
                StatusBadge(
                    text: role.roleDisplayName,
                    foreground: role.isAdmin ? AppTheme.accent : AppTheme.textSecondary,
                    background: role.isAdmin ? AppTheme.accentSoft : AppTheme.subtleBackground
                )
            }
        }
    }

    private var loadingPlaceholder: some View {
        VStack(spacing: 14) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 12) {
                    RoundedRectangle(cornerRadius: 6).fill(AppTheme.subtleBackground).frame(width: 140, height: 16)
                    RoundedRectangle(cornerRadius: 8).fill(AppTheme.subtleBackground).frame(width: 180, height: 32)
                    RoundedRectangle(cornerRadius: 99).fill(AppTheme.subtleBackground).frame(height: 8)
                }
                .telemetryCard()
            }
        }
        .redacted(reason: .placeholder)
    }

    private func inlineErrorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.caption)
            Text(message)
                .font(.caption)
            Spacer()
        }
        .foregroundStyle(AppTheme.danger)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                .fill(AppTheme.dangerSoft)
        )
    }
}
