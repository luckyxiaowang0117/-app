import Charts
import SwiftUI
import UIKit

struct TrafficOverviewView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var statsVM: StatsViewModel

    @State private var calibratingPool: PoolInfo?
    @State private var detailPool: PoolInfo?
    @State private var chartPoolKey: String = "main"
    @State private var selectedBarID: String?
    @State private var animateSeed: Int = 0

    private var isAdmin: Bool {
        appState.user?.isAdmin == true
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 13) {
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

                        // 1. 日本主力 Hero 焦点大卡片
                        if let mainPool = stats.orderedPools.first(where: { $0.key == "main" })?.pool ?? stats.orderedPools.first?.pool {
                            HeroMainPoolCard(
                                pool: mainPool,
                                todayGB: stats.summaries?[mainPool.server]?.todayGB ?? 0,
                                isHistorical: statsVM.isHistoricalMonth,
                                isAdmin: isAdmin,
                                animateSeed: animateSeed,
                                onCalibrate: { calibratingPool = mainPool }
                            )
                        }

                        // 2. 即将到期 · 不再续订紧凑双卡
                        let retiring = stats.orderedPools.filter { $0.key != "main" }
                        if appState.showRetiringNodes && !retiring.isEmpty {
                            retiringSection(retiring, summaries: stats.summaries)
                        }

                        // 3. 用户本月用量排行（日本主力，按设备上报聚合）
                        UserUsageBreakdownCard(
                            devices: stats.devices,
                            officialUsedGB: stats.orderedPools.first(where: { $0.key == "main" })?.pool.usedGB ?? 0,
                            isHistorical: statsVM.isHistoricalMonth,
                            onSelectOwner: { owner in
                                jumpToDevices(owner: owner, sortOnline: false)
                            }
                        )

                        // 4. 设备本月分布 Top 5 柱状图（SwiftUI Charts）
                        DeviceTop5ChartCard(
                            devices: stats.devices,
                            selectedPoolKey: $chartPoolKey,
                            selectedBarID: $selectedBarID,
                            showRetiringPools: appState.showRetiringNodes,
                            isHistorical: statsVM.isHistoricalMonth
                        )

                        // 5. 当前在线 2×2 设备类型图标卡片
                        if !statsVM.isHistoricalMonth {
                            onlineDevicesSection(stats)
                        }

                        Text("数据更新于 \(Formatting.relativeTime(stats.updatedAt))（\(Formatting.clockTime(stats.updatedAt))）· 三池独立统计，互不相加")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.textMuted)
                            .multilineTextAlignment(.center)
                            .padding(.top, 2)
                            .padding(.bottom, 10)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .refreshable {
                await statsVM.refresh()
                animateSeed += 1
            }
            .onChange(of: statsVM.stats?.updatedAt) { _, _ in
                animateSeed += 1
                if let devs = statsVM.stats?.devices {
                    appState.pruneDeviceOverrides(validIDs: Set(devs.map(\.deviceID)))
                }
            }
            .onChange(of: appState.showRetiringNodes) { _, show in
                if !show && chartPoolKey != "main" {
                    chartPoolKey = "main"
                    selectedBarID = nil
                }
            }
            .navigationTitle("流量概览")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        Task {
                            await statsVM.refresh()
                            animateSeed += 1
                        }
                    } label: {
                        if statsVM.isLoading {
                            ProgressView().tint(AppTheme.accent)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(statsVM.isLoading)
                    .accessibilityLabel("刷新")
                }
            }
            .sheet(item: $calibratingPool) { pool in
                SetPoolUsedSheet(pool: pool, month: statsVM.selectedMonth) { usedGB in
                    try await statsVM.setPoolUsed(server: pool.server, month: statsVM.selectedMonth, usedGB: usedGB)
                    appState.showToast("实际用量已校准", kind: .success)
                }
            }
            .sheet(item: $detailPool) { pool in
                PoolDetailSheet(
                    pool: pool,
                    todayGB: statsVM.stats?.summaries?[pool.server]?.todayGB ?? 0,
                    isHistorical: statsVM.isHistoricalMonth,
                    isAdmin: isAdmin,
                    onCalibrate: {
                        let target = pool
                        detailPool = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            calibratingPool = target
                        }
                    }
                )
            }
        }
    }

    private func jumpToDevices(owner: String, sortOnline: Bool) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        statsVM.ownerFilter = owner
        statsVM.sortOption = sortOnline ? .lastSeen : .month
        appState.selectedTab = .devices
    }

    // MARK: - 顶部月份栏

    private var monthToolbar: some View {
        HStack(spacing: 8) {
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
                    HStack(spacing: 5) {
                        Image(systemName: "calendar")
                            .font(.caption.weight(.semibold))
                        Text(Formatting.monthLabel(statsVM.selectedMonth, isCurrent: statsVM.selectedMonth == statsVM.months.first))
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                    .foregroundStyle(AppTheme.textPrimary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous).fill(AppTheme.cardBackground))
                    .overlay(RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous).strokeBorder(AppTheme.border, lineWidth: 1))
                }
                .disabled(statsVM.isLoading)
            }

            if statsVM.isHistoricalMonth {
                StatusBadge(text: "历史归档", foreground: AppTheme.warning, background: AppTheme.warningSoft)
            }

            Spacer()

            if let updated = statsVM.stats?.updatedAt {
                HStack(spacing: 5) {
                    Circle()
                        .fill(statsVM.isHistoricalMonth ? AppTheme.offline : AppTheme.online)
                        .frame(width: 6, height: 6)
                    Text(statsVM.isHistoricalMonth ? "归档数据" : "\(Formatting.clockTime(updated)) 同步")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                        .monospacedDigit()
                }
            }
        }
    }

    // MARK: - 即将到期双卡

    private func retiringSection(_ items: [(key: String, pool: PoolInfo)], summaries: [String: PoolSummary]?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("即将到期 · 不再续订")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)
                Spacer()
                StatusBadge(text: "点卡片看详情", foreground: AppTheme.textMuted, background: AppTheme.subtleBackground)
            }

            HStack(spacing: 10) {
                ForEach(items, id: \.key) { item in
                    let p = item.pool
                    let pct = p.usagePercentage
                    let tint = item.key == "vultr" ? Color(hex: 0xA78BFA) : Color(hex: 0x38BDF8)
                    Button {
                        detailPool = p
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 4) {
                                Text(p.label)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Text(String(format: "%.1f%%", pct))
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(AppTheme.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(AppTheme.subtleBackground))
                            }

                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text(Formatting.gbNumber(p.usedGB))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .monospacedDigit()
                                Text("G / \(Int(p.totalGB))")
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.textMuted)
                                    .monospacedDigit()
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(AppTheme.subtleBackground)
                                    Capsule()
                                        .fill(tint)
                                        .frame(width: max(3, geo.size.width * CGFloat(min(100, pct) / 100)))
                                }
                            }
                            .frame(height: 5)

                            HStack {
                                if let bal = p.balance {
                                    Text("余额 \(Formatting.usd(bal))")
                                        .monospacedDigit()
                                } else {
                                    Text("\(p.resetDay)日重置")
                                        .monospacedDigit()
                                }
                                Spacer()
                                Text("详情 ›")
                            }
                            .font(.caption2)
                            .foregroundStyle(AppTheme.textMuted)
                        }
                        .telemetryCard(cornerRadius: 15, padding: 12)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 当前在线 2×2 设备类型卡片

    private func onlineDevicesSection(_ stats: StatsResponse) -> some View {
        let onlineDevices = stats.devices.filter(\.isEffectivelyOnline)
            .sorted { $0.mainUsage.todayGB > $1.mainUsage.todayGB }

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("当前在线 \(stats.summary.onlineDevices) / \(stats.summary.totalDevices) 台")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)
                    .monospacedDigit()
                Spacer()
                Button {
                    jumpToDevices(owner: "ALL", sortOnline: true)
                } label: {
                    Text("查看全部 ›")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                }
                .buttonStyle(.plain)
            }

            if onlineDevices.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "moon.zzz")
                        .foregroundStyle(AppTheme.textMuted)
                    Text("暂无在线设备（2 分钟内活跃）")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                    Spacer()
                }
                .telemetryCard(cornerRadius: 14, padding: 13)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(onlineDevices.prefix(4)) { dev in
                        let kind = appState.effectiveDeviceKind(for: dev)
                        Button {
                            jumpToDevices(owner: dev.owner.isEmpty ? "ALL" : dev.owner, sortOnline: true)
                        } label: {
                            HStack(spacing: 9) {
                                DeviceKindIconBadge(kind: kind, isOnline: true, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(dev.name.isEmpty ? dev.deviceID : dev.name)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.textPrimary)
                                        .lineLimit(1)
                                    HStack(spacing: 4) {
                                        Text(dev.owner)
                                            .foregroundStyle(AppTheme.textMuted)
                                            .lineLimit(1)
                                        Spacer(minLength: 2)
                                        Text(String(format: "%.2fG", dev.mainUsage.todayGB))
                                            .foregroundStyle(AppTheme.accent)
                                            .fontWeight(.semibold)
                                            .monospacedDigit()
                                    }
                                    .font(.system(size: 10))
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(AppTheme.cardBackground))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(AppTheme.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 极简图例
                HStack(spacing: 12) {
                    ForEach(DeviceKind.selectableCases) { kind in
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(kind.tintColor)
                                .frame(width: 7, height: 7)
                            Text(kind.shortLabel)
                                .font(.system(size: 10))
                                .foregroundStyle(AppTheme.textMuted)
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(AppTheme.subtleBackground))
            }
        }
    }

    private var loadingPlaceholder: some View {
        VStack(spacing: 13) {
            RoundedRectangle(cornerRadius: 20).fill(AppTheme.cardBackground).frame(height: 230)
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 15).fill(AppTheme.cardBackground).frame(height: 98)
                RoundedRectangle(cornerRadius: 15).fill(AppTheme.cardBackground).frame(height: 98)
            }
            RoundedRectangle(cornerRadius: 20).fill(AppTheme.cardBackground).frame(height: 170)
        }
        .redacted(reason: .placeholder)
    }

    private func inlineErrorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill").font(.caption)
            Text(message).font(.caption)
            Spacer()
        }
        .foregroundStyle(AppTheme.danger)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous).fill(AppTheme.dangerSoft))
    }
}

// MARK: - 日本主力 Hero 焦点大卡片

private struct HeroMainPoolCard: View {
    let pool: PoolInfo
    let todayGB: Double
    let isHistorical: Bool
    let isAdmin: Bool
    let animateSeed: Int
    let onCalibrate: () -> Void

    @State private var animatedRemainPct: Double = 0
    @State private var animatedUsedPct: Double = 0

    private var pct: Double { pool.usagePercentage }
    private var remainPct: Double { max(0, 100 - pct) }
    private var elapsedDays: Int { max(0, 30 - pool.daysLeft) }
    private var safePerDay: Double { pool.totalGB / 30.0 }
    private var remainingPerDay: Double { pool.remainingGB / Double(max(1, pool.daysLeft)) }

    private var statusColor: Color {
        if pct >= 95 { return AppTheme.danger }
        if pct >= 80 { return AppTheme.warning }
        return AppTheme.online
    }

    private var statusSoft: Color {
        if pct >= 95 { return AppTheme.dangerSoft }
        if pct >= 80 { return AppTheme.warningSoft }
        return AppTheme.onlineSoft
    }

    private var healthText: String {
        if pool.throttled == true { return "已触及限速状态，请留意" }
        if pct >= 95 { return "接近配额上限，注意控制消耗" }
        if pct >= 80 { return "用量偏高，建议留意剩余额度" }
        return String(format: "充裕，低于安全线 (%.1f G/天)", safePerDay)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 顶部
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(pool.label)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(AppTheme.textPrimary)
                        StatusBadge(text: "长期主力", foreground: AppTheme.accent, background: AppTheme.accentSoft)
                        if pool.throttled == true {
                            StatusBadge(text: "已限速", foreground: AppTheme.danger, background: AppTheme.dangerSoft)
                        }
                    }
                    Text(pool.isOfficial ? "\(pool.sourceBadgeText) · 三池独立不相加" : "采集量口径 · 三池独立不相加")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                }
                Spacer(minLength: 4)
                StatusBadge(
                    text: "已用 \(Formatting.percent(pct))",
                    foreground: statusColor,
                    background: statusSoft
                )
                .monospacedDigit()
            }

            // 中部：大数字 + 圆形剩余环
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Formatting.gbNumber(pool.usedGB))
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(AppTheme.textPrimary)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                        Text("GB")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AppTheme.textSecondary)
                        Text("/ \(Formatting.poolTotalGB(pool.totalGB))")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .monospacedDigit()
                    }
                    if isHistorical {
                        Text("历史月份总结，仅供回溯查看")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.textMuted)
                    } else {
                        HStack(spacing: 3) {
                            Text("额度评估：")
                                .foregroundStyle(AppTheme.textSecondary)
                            Text(healthText)
                                .fontWeight(.semibold)
                                .foregroundStyle(statusColor)
                        }
                        .font(.caption2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    }
                }
                Spacer(minLength: 4)
                ZStack {
                    Circle()
                        .stroke(AppTheme.subtleBackground, lineWidth: 6.5)
                    Circle()
                        .trim(from: 0, to: CGFloat(animatedRemainPct / 100))
                        .stroke(statusColor, style: StrokeStyle(lineWidth: 6.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 1) {
                        Text(String(format: "%.1f%%", remainPct))
                            .font(.system(size: 13.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(statusColor)
                        Text("剩余可用")
                            .font(.system(size: 8.5))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .frame(width: 76, height: 76)
            }

            ProgressBarTrack(percentage: animatedUsedPct, height: 7)

            // 2×2 四格微指标（历史月自动精简为 2 格）
            if isHistorical {
                HStack(spacing: 8) {
                    metricTile("当月已用", "\(Formatting.gbNumber(pool.usedGB)) G", "归档总额")
                    metricTile("当月剩余", "\(Formatting.gbNumber(pool.remainingGB)) G", "不结转至下月")
                }
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    metricTile("今日已用", "\(Formatting.gbNumber(todayGB)) G", "实时累计", valueColor: AppTheme.accent)
                    metricTile("剩余可用", "\(Formatting.gbNumber(pool.remainingGB)) G", "本月剩余额度")
                    if elapsedDays <= 1 {
                        // 首日防失真：避免拿含基线的总量硬除 1 天
                        metricTile("周期日均", "今日 \(Formatting.gbNumber(todayGB)) G", "首日采集口径")
                    } else {
                        let daily = pool.collectedGB / Double(elapsedDays)
                        metricTile("周期日均", String(format: "%.2f G/天", daily), String(format: "已过 %d 天 · 安全线 %.1fG", elapsedDays, safePerDay))
                    }
                    metricTile(
                        "剩余日均可用",
                        String(format: "%.1f G/天", remainingPerDay),
                        pool.daysLeft <= 0 ? "今日重置" : "剩 \(pool.daysLeft) 天均分",
                        valueColor: statusColor,
                        highlightBorder: true
                    )
                }
            }

            Divider().overlay(AppTheme.border)
            HStack {
                if isHistorical {
                    Text("历史月份（每月 \(pool.resetDay) 日重置）")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                } else {
                    Text("每月 \(pool.resetDay) 日重置（\(Formatting.resetDateShort(pool.resetDate))）· 剩 \(pool.daysLeft) 天")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textMuted)
                }
                Spacer()
                if isAdmin {
                    Button("校准", action: onCalibrate)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(AppTheme.accentSoft))
                        .buttonStyle(.plain)
                }
            }
        }
        .padding(15)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(AppTheme.cardBackground)
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(
                    RadialGradient(
                        colors: [AppTheme.accent.opacity(0.11), .clear],
                        center: .topTrailing,
                        startRadius: 8,
                        endRadius: 200
                    )
                )
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(AppTheme.borderStrong, lineWidth: 1)
        )
        .onAppear { runAnimation() }
        .onChange(of: animateSeed) { _, _ in runAnimation() }
    }

    private func runAnimation() {
        withAnimation(.spring(response: 0.65, dampingFraction: 0.86)) {
            animatedRemainPct = remainPct
            animatedUsedPct = max(pct, 1.5)
        }
    }

    private func metricTile(_ title: String, _ value: String, _ note: String, valueColor: Color? = nil, highlightBorder: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(AppTheme.textMuted)
            Text(value)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(valueColor ?? AppTheme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            Text(note)
                .font(.system(size: 9.5))
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AppTheme.subtleBackground.opacity(0.65)))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(highlightBorder ? AppTheme.accent.opacity(0.28) : AppTheme.border, lineWidth: 1)
        )
    }
}

// MARK: - 用户本月用量排行（日本主力）

private struct UserUsageBreakdownCard: View {
    let devices: [DeviceItem]
    let officialUsedGB: Double
    let isHistorical: Bool
    let onSelectOwner: (String) -> Void

    private struct Row: Identifiable {
        var id: String { owner }
        let owner: String
        let monthGB: Double
        let todayGB: Double
        let deviceCount: Int
        let onlineCount: Int
    }

    private var rows: [Row] {
        var dict: [String: (m: Double, t: Double, c: Int, o: Int)] = [:]
        for d in devices {
            let key = d.owner.isEmpty ? "未归属" : d.owner
            var cur = dict[key] ?? (0, 0, 0, 0)
            cur.m += d.mainUsage.monthGB
            cur.t += d.mainUsage.todayGB
            cur.c += 1
            if d.isEffectivelyOnline { cur.o += 1 }
            dict[key] = cur
        }
        return dict.map { Row(owner: $0.key, monthGB: $0.value.m, todayGB: $0.value.t, deviceCount: $0.value.c, onlineCount: $0.value.o) }
            .sorted { $0.monthGB > $1.monthGB }
    }

    var body: some View {
        let list = rows
        let maxVal = max(list.map(\.monthGB).max() ?? 0, 1)
        let sumDevices = list.reduce(0) { $0 + $1.monthGB }
        let gap = officialUsedGB - sumDevices

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("用户本月用量（日本主力）")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text("按设备上报聚合 · 点击用户直达筛选")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                }
                Spacer()
                StatusBadge(text: "\(list.count) 位用户", foreground: AppTheme.accent, background: AppTheme.accentSoft)
            }

            if list.isEmpty {
                Text("暂无归属用量数据")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            } else {
                VStack(spacing: 8) {
                    ForEach(list) { row in
                        Button {
                            onSelectOwner(row.owner)
                        } label: {
                            VStack(spacing: 4) {
                                HStack(spacing: 4) {
                                    Text(row.owner)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.textPrimary)
                                    Text(isHistorical ? "\(row.deviceCount)台" : "\(row.deviceCount)台 · \(row.onlineCount)在线")
                                        .font(.system(size: 10))
                                        .foregroundStyle(AppTheme.textMuted)
                                    Spacer()
                                    Text(String(format: "%.2f G", row.monthGB))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.textPrimary)
                                        .monospacedDigit()
                                    if !isHistorical {
                                        Text(String(format: "今 %.2f", row.todayGB))
                                            .font(.system(size: 10))
                                            .foregroundStyle(AppTheme.textMuted)
                                            .monospacedDigit()
                                    }
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(AppTheme.subtleBackground)
                                        Capsule()
                                            .fill(LinearGradient(colors: [AppTheme.accent, Color(hex: 0x38BDF8)], startPoint: .leading, endPoint: .trailing))
                                            .frame(width: max(3, geo.size.width * CGFloat(row.monthGB / maxVal)))
                                    }
                                }
                                .frame(height: 5)
                            }
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if gap > 1.0 && !isHistorical {
                Text(String(format: "说明：设备上报合计 %.2f G，与官方总额差 %.2f G 为基线或未归因流量。", sumDevices, gap))
                    .font(.system(size: 10))
                    .foregroundStyle(AppTheme.textMuted)
                    .monospacedDigit()
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(AppTheme.subtleBackground.opacity(0.6)))
            }
        }
        .telemetryCard(cornerRadius: 20, padding: 15)
    }
}

// MARK: - 设备本月分布 Top 5 柱状图（SwiftUI Charts）

private struct DeviceTop5ChartCard: View {
    let devices: [DeviceItem]
    @Binding var selectedPoolKey: String
    @Binding var selectedBarID: String?
    let showRetiringPools: Bool
    let isHistorical: Bool

    private struct BarDatum: Identifiable {
        let id: String
        let shortName: String
        let fullName: String
        let owner: String
        let monthGB: Double
        let todayGB: Double
    }

    private var data: [BarDatum] {
        devices.map { d in
            let usage = d.servers[selectedPoolKey] ?? .zero
            let full = d.name.isEmpty ? d.deviceID : d.name
            let short = full.count > 6 ? String(full.prefix(6)) : full
            return BarDatum(id: d.deviceID, shortName: short, fullName: full, owner: d.owner, monthGB: usage.monthGB, todayGB: usage.todayGB)
        }
        .sorted { $0.monthGB > $1.monthGB }
        .prefix(5)
        .map { $0 }
    }

    var body: some View {
        let bars = data
        let active = bars.first(where: { $0.id == selectedBarID }) ?? bars.first

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("设备本月分布 (Top 5)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text("点柱子查看详情 · 绝不将三池相加")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                }
                Spacer()
                if showRetiringPools {
                    HStack(spacing: 4) {
                        poolPill("main", "主力")
                        poolPill("night", "临时")
                        poolPill("vultr", "Vultr")
                    }
                } else {
                    StatusBadge(text: "日本主力", foreground: AppTheme.accent, background: AppTheme.accentSoft)
                }
            }

            if let active {
                HStack {
                    Text("\(active.fullName) · \(active.owner)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text(isHistorical
                         ? String(format: "本月 %.2f G", active.monthGB)
                         : String(format: "本月 %.2f G / 今日 %.2f G", active.monthGB, active.todayGB))
                        .font(.caption2)
                        .foregroundStyle(AppTheme.accent)
                        .monospacedDigit()
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(AppTheme.subtleBackground.opacity(0.65)))
            }

            if bars.isEmpty {
                Text("暂无设备排行数据")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .frame(height: 110)
            } else {
                Chart(bars) { item in
                    BarMark(
                        x: .value("设备", item.shortName),
                        y: .value("本月(G)", item.monthGB)
                    )
                    .foregroundStyle(
                        (item.id == active?.id)
                            ? LinearGradient(colors: [AppTheme.accent, Color(hex: 0x38BDF8)], startPoint: .top, endPoint: .bottom)
                            : LinearGradient(colors: [AppTheme.accent.opacity(0.55), Color(hex: 0x38BDF8).opacity(0.35)], startPoint: .top, endPoint: .bottom)
                    )
                    .cornerRadius(6)
                    .annotation(position: .top) {
                        Text(item.monthGB >= 10 ? String(format: "%.1fG", item.monthGB) : String(format: "%.2fG", item.monthGB))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(item.id == active?.id ? AppTheme.accent : AppTheme.textSecondary)
                            .monospacedDigit()
                    }
                }
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                            .font(.system(size: 9.5))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .chartOverlay { proxy in
                    GeometryReader { _ in
                        Rectangle().fill(.clear).contentShape(Rectangle())
                            .onTapGesture { location in
                                if let tappedName: String = proxy.value(atX: location.x),
                                   let hit = bars.first(where: { $0.shortName == tappedName }) {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    selectedBarID = hit.id
                                }
                            }
                    }
                }
                .frame(height: 132)
            }
        }
        .telemetryCard(cornerRadius: 20, padding: 15)
    }

    private func poolPill(_ key: String, _ title: String) -> some View {
        let active = selectedPoolKey == key
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            selectedPoolKey = key
            selectedBarID = nil
        } label: {
            Text(title)
                .font(.system(size: 10, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? AppTheme.accent : AppTheme.textSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(active ? AppTheme.accentSoft : AppTheme.subtleBackground))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 到期节点详情弹窗

private struct PoolDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    let pool: PoolInfo
    let todayGB: Double
    let isHistorical: Bool
    let isAdmin: Bool
    let onCalibrate: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("节点信息") {
                    row("当前已用", "\(Formatting.gbNumber(pool.usedGB)) G / \(Formatting.poolTotalGB(pool.totalGB))")
                    if !isHistorical {
                        row("今日增量", Formatting.gb(todayGB))
                    }
                    row("数据来源", pool.isOfficial ? pool.sourceBadgeText : "设备采集量")
                    row("重置日期", "每月 \(pool.resetDay) 日（剩 \(pool.daysLeft) 天）")
                    row("续订状态", pool.server == "main" ? "长期主力" : "到期不再续订")
                }

                if pool.balance != nil || pool.pendingCharges != nil {
                    Section("账户账单") {
                        if let bal = pool.balance {
                            row("当前余额", Formatting.usd(bal))
                        }
                        if let pending = pool.pendingCharges {
                            row("待扣费用", Formatting.usd(pending))
                        }
                    }
                }

                if pool.baselineGB > 0.01 {
                    Section("口径说明") {
                        row("历史基线", Formatting.gb(pool.baselineGB))
                        row("采集累计", Formatting.gb(pool.collectedGB))
                    }
                }

                if isAdmin {
                    Section {
                        Button("校准实际用量") {
                            onCalibrate()
                        }
                        .foregroundStyle(AppTheme.accent)
                    }
                }
            }
            .navigationTitle(pool.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func row(_ key: String, _ val: String) -> some View {
        HStack {
            Text(key).foregroundStyle(AppTheme.textSecondary)
            Spacer()
            Text(val).fontWeight(.medium).monospacedDigit()
        }
    }
}
