import SwiftUI
import WidgetKit

struct TrafficWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let selectedServer: String
    let selectedUsername: String?
    let isPlaceholder: Bool
}

struct TrafficWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TrafficWidgetEntry {
        TrafficWidgetEntry(
            date: Date(),
            snapshot: .preview,
            selectedServer: "main",
            selectedUsername: "xiaowang",
            isPlaceholder: true
        )
    }

    func snapshot(for configuration: SelectPoolIntent, in context: Context) async -> TrafficWidgetEntry {
        let data = WidgetDataStore.load() ?? .preview
        return TrafficWidgetEntry(
            date: Date(),
            snapshot: data,
            selectedServer: configuration.pool.rawValue,
            selectedUsername: configuration.user?.id,
            isPlaceholder: context.isPreview && WidgetDataStore.load() == nil
        )
    }

    func timeline(for configuration: SelectPoolIntent, in context: Context) async -> Timeline<TrafficWidgetEntry> {
        let cached = WidgetDataStore.load()

        // 若本地已有 20 分钟内的快照，直接秒回，绝不阻塞在网络请求上
        if let cached, abs(Date().timeIntervalSince(cached.updatedAt)) < 1200 {
            let entry = TrafficWidgetEntry(
                date: Date(),
                snapshot: cached,
                selectedServer: configuration.pool.rawValue,
                selectedUsername: configuration.user?.id,
                isPlaceholder: false
            )
            let nextRefresh = Calendar.current.date(
                byAdding: .minute,
                value: WidgetConstants.autoRefreshIntervalMinutes,
                to: Date()
            ) ?? Date().addingTimeInterval(TimeInterval(WidgetConstants.autoRefreshIntervalMinutes * 60))
            return Timeline(entries: [entry], policy: .after(nextRefresh))
        }

        let result = await WidgetStatsFetcher.fetchLatest()
        let nextMinutes: Int
        let snapshot: WidgetSnapshot?

        switch result {
        case .success(let fresh):
            WidgetDataStore.save(fresh)
            snapshot = fresh
            nextMinutes = WidgetConstants.autoRefreshIntervalMinutes
        case .unauthorized:
            SharedSessionStore.clear()
            WidgetDataStore.clear()
            snapshot = nil
            nextMinutes = WidgetConstants.autoRefreshIntervalMinutes
        case .noSession:
            snapshot = cached
            nextMinutes = WidgetConstants.autoRefreshIntervalMinutes
        case .failure:
            snapshot = cached
            nextMinutes = WidgetConstants.retryIntervalMinutes
        }

        let entry = TrafficWidgetEntry(
            date: Date(),
            snapshot: snapshot,
            selectedServer: configuration.pool.rawValue,
            selectedUsername: configuration.user?.id,
            isPlaceholder: false
        )
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: nextMinutes, to: Date())
            ?? Date().addingTimeInterval(TimeInterval(nextMinutes * 60))
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }
}

// MARK: - 小组件后台自动拉取

private enum WidgetFetchResult {
    case success(WidgetSnapshot)
    case unauthorized
    case noSession
    case failure
}

private enum WidgetStatsFetcher {
    private struct MinimalStatsResponse: Decodable {
        let username: String
        let role: String
        let updatedAt: String?
        let pools: [String: MinimalPool]?
        let summary: MinimalSummary
        let devices: [MinimalDevice]?

        enum CodingKeys: String, CodingKey {
            case username
            case role
            case updatedAt = "updated_at"
            case pools
            case summary
            case devices
        }
    }

    private struct MinimalSummary: Decodable {
        let onlineDevices: Int
        let totalDevices: Int

        enum CodingKeys: String, CodingKey {
            case onlineDevices = "online_devices"
            case totalDevices = "total_devices"
        }
    }

    private struct MinimalPool: Decodable {
        let server: String
        let label: String
        let totalGB: Double
        let usedGB: Double
        let daysLeft: Int
        let officialRemainingGB: Double?
        let throttled: Bool?

        enum CodingKeys: String, CodingKey {
            case server
            case label
            case totalGB = "total_gb"
            case usedGB = "used_gb"
            case daysLeft = "days_left"
            case officialRemainingGB = "official_remaining_gb"
            case throttled
        }

        var remainingGB: Double {
            if let officialRemainingGB { return max(0, officialRemainingGB) }
            return max(0, totalGB - usedGB)
        }
    }

    private struct MinimalServerUsage: Decodable {
        let todayGB: Double
        let monthGB: Double

        enum CodingKeys: String, CodingKey {
            case todayGB = "today_gb"
            case monthGB = "month_gb"
        }
    }

    private struct MinimalDevice: Decodable {
        let deviceID: String
        let name: String
        let owner: String
        let online: Bool
        let enabled: Bool
        let servers: [String: MinimalServerUsage]

        enum CodingKeys: String, CodingKey {
            case deviceID = "device_id"
            case name
            case owner
            case online
            case enabled
            case servers
        }

        var isEffectivelyOnline: Bool { online && enabled }
        var mainTodayGB: Double { servers["main"]?.todayGB ?? 0 }
        var mainMonthGB: Double { servers["main"]?.monthGB ?? 0 }
    }

    private static let isoWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func fetchLatest() async -> WidgetFetchResult {
        guard let sessionValue = SharedSessionStore.load() else {
            return .noSession
        }
        guard let url = URL(string: "\(WidgetConstants.baseURLString)/api/stats") else {
            return .failure
        }

        var req = URLRequest(url: url, timeoutInterval: 5)
        req.httpMethod = "GET"
        req.assumesHTTP3Capable = false
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("session=\(sessionValue)", forHTTPHeaderField: "Cookie")

        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 6
        let session = URLSession(configuration: config)

        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else { return .failure }
            if http.statusCode == 401 { return .unauthorized }
            guard (200...299).contains(http.statusCode) else { return .failure }

            let decoded = try JSONDecoder().decode(MinimalStatsResponse.self, from: data)
            guard let poolsDict = decoded.pools else { return .failure }

            let shortNames: [String: String] = [
                "main": "日本主力",
                "night": "临时节点",
                "vultr": "店内 Vultr"
            ]
            let orderedKeys = ["main", "night", "vultr"]
            let pools = orderedKeys.compactMap { key -> WidgetPoolSnapshot? in
                guard let p = poolsDict[key] else { return nil }
                return WidgetPoolSnapshot(
                    server: p.server,
                    shortLabel: shortNames[key] ?? p.label,
                    usedGB: p.usedGB,
                    totalGB: p.totalGB,
                    remainingGB: p.remainingGB,
                    daysLeft: p.daysLeft,
                    throttled: p.throttled == true
                )
            }
            guard !pools.isEmpty else { return .failure }

            let allDevices = decoded.devices ?? []
            var grouped: [String: [MinimalDevice]] = [:]
            var ownerOrder: [String] = []
            for d in allDevices {
                let key = d.owner.isEmpty ? decoded.username : d.owner
                if grouped[key] == nil {
                    grouped[key] = []
                    ownerOrder.append(key)
                }
                grouped[key]?.append(d)
            }

            func makeSummary(username: String, displayName: String, list: [MinimalDevice], includeOwner: Bool) -> WidgetUserSummary {
                let todaySum = list.reduce(0.0) { $0 + $1.mainTodayGB }
                let onlineCnt = list.filter(\.isEffectivelyOnline).count
                let top = list.sorted { a, b in
                    if a.mainTodayGB != b.mainTodayGB { return a.mainTodayGB > b.mainTodayGB }
                    if a.isEffectivelyOnline != b.isEffectivelyOnline { return a.isEffectivelyOnline && !b.isEffectivelyOnline }
                    return a.mainMonthGB > b.mainMonthGB
                }
                .prefix(2)
                .map { dev in
                    let base = dev.name.isEmpty ? dev.deviceID : dev.name
                    let title = includeOwner && !dev.owner.isEmpty ? "\(base) (\(dev.owner))" : base
                    return WidgetDeviceActivity(
                        deviceID: dev.deviceID,
                        displayName: title,
                        todayMainGB: dev.mainTodayGB,
                        online: dev.isEffectivelyOnline
                    )
                }
                return WidgetUserSummary(
                    username: username,
                    displayName: displayName,
                    todayMainGB: todaySum,
                    onlineDevices: onlineCnt,
                    totalDevices: list.count,
                    topDevices: Array(top)
                )
            }

            var userSummaries: [WidgetUserSummary] = ownerOrder.compactMap { owner in
                guard let list = grouped[owner] else { return nil }
                return makeSummary(username: owner, displayName: owner, list: list, includeOwner: false)
            }
            if decoded.role == "admin" && ownerOrder.count > 1 {
                userSummaries.append(
                    makeSummary(
                        username: WidgetConstants.allUsersID,
                        displayName: "全部用户",
                        list: allDevices,
                        includeOwner: true
                    )
                )
            }

            let updatedDate: Date
            if let str = decoded.updatedAt {
                updatedDate = isoWithFractional.date(from: str) ?? isoStandard.date(from: str) ?? Date()
            } else {
                updatedDate = Date()
            }

            return .success(WidgetSnapshot(
                updatedAt: updatedDate,
                onlineDevices: decoded.summary.onlineDevices,
                totalDevices: decoded.summary.totalDevices,
                pools: pools,
                users: userSummaries,
                defaultUsername: decoded.username
            ))
        } catch {
            return .failure
        }
    }
}

struct NodeStatsQuickProvider: TimelineProvider {
    func placeholder(in context: Context) -> TrafficWidgetEntry {
        TrafficWidgetEntry(
            date: Date(),
            snapshot: .preview,
            selectedServer: "main",
            selectedUsername: nil,
            isPlaceholder: true
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (TrafficWidgetEntry) -> Void) {
        let data = WidgetDataStore.load() ?? .preview
        completion(TrafficWidgetEntry(
            date: Date(),
            snapshot: data,
            selectedServer: "main",
            selectedUsername: data.defaultUsername,
            isPlaceholder: false
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TrafficWidgetEntry>) -> Void) {
        let cached = WidgetDataStore.load()
        if let cached, abs(Date().timeIntervalSince(cached.updatedAt)) < 1200 {
            let entry = TrafficWidgetEntry(
                date: Date(),
                snapshot: cached,
                selectedServer: "main",
                selectedUsername: cached.defaultUsername,
                isPlaceholder: false
            )
            let next = Date().addingTimeInterval(TimeInterval(WidgetConstants.autoRefreshIntervalMinutes * 60))
            completion(Timeline(entries: [entry], policy: .after(next)))
            return
        }

        Task {
            let result = await WidgetStatsFetcher.fetchLatest()
            let snapshot: WidgetSnapshot?
            let nextMinutes: Int
            switch result {
            case .success(let fresh):
                WidgetDataStore.save(fresh)
                snapshot = fresh
                nextMinutes = WidgetConstants.autoRefreshIntervalMinutes
            case .unauthorized:
                SharedSessionStore.clear()
                WidgetDataStore.clear()
                snapshot = nil
                nextMinutes = WidgetConstants.autoRefreshIntervalMinutes
            case .noSession:
                snapshot = cached
                nextMinutes = WidgetConstants.autoRefreshIntervalMinutes
            case .failure:
                snapshot = cached
                nextMinutes = WidgetConstants.retryIntervalMinutes
            }
            let entry = TrafficWidgetEntry(
                date: Date(),
                snapshot: snapshot,
                selectedServer: "main",
                selectedUsername: snapshot?.defaultUsername,
                isPlaceholder: false
            )
            let next = Date().addingTimeInterval(TimeInterval(nextMinutes * 60))
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }
}

/// 不依赖 AppIntents 的稳定版小组件，兼容所有第三方签名工具与真机环境
struct NodeStatsQuickWidget: Widget {
    let kind: String = "NodeStatsQuickWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: kind,
            provider: NodeStatsQuickProvider()
        ) { entry in
            TrafficWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("节点流量统计（直显版）")
        .description("免配置直显：小号日本主力，中号日本主力 + 当前账号今日最活跃设备（高兼容）。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NodeStatsTrafficWidget: Widget {
    let kind: String = WidgetConstants.widgetKind

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectPoolIntent.self,
            provider: TrafficWidgetProvider()
        ) { entry in
            TrafficWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("节点流量统计（可编辑）")
        .description("长按编辑：小号可选流量池，中号可选指定用户。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - 视觉 Token（严格对齐 HTML 预览稿）

private enum WTheme {
    static func bgTop(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x151D28) : Color(hex: 0xF9FBFD)
    }

    static func bgBottom(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x121821) : Color(hex: 0xFFFFFF)
    }

    static func subtle(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.055) : Color(hex: 0x0F172A).opacity(0.045)
    }

    static func divider(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color(hex: 0x0F172A).opacity(0.08)
    }

    static func textPrimary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xF1F5F9) : Color(hex: 0x0F172A)
    }

    static func textSecondary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x9FB0C4) : Color(hex: 0x475569)
    }

    static func textMuted(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x6E8096) : Color(hex: 0x64748B)
    }

    static func track(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.085) : Color(hex: 0x0F172A).opacity(0.085)
    }

    static func accent(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x2DD4BF) : Color(hex: 0x0F766E)
    }

    static func accentSoft(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x2DD4BF).opacity(0.14) : Color(hex: 0x0F766E).opacity(0.10)
    }

    static func warn(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xF59E0B) : Color(hex: 0xB45309)
    }

    static func warnSoft(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xF59E0B).opacity(0.16) : Color(hex: 0xD97706).opacity(0.12)
    }

    static func danger(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xEF4444) : Color(hex: 0xDC2626)
    }

    static func dangerSoft(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xEF4444).opacity(0.16) : Color(hex: 0xDC2626).opacity(0.11)
    }

    static func online(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x22C55E) : Color(hex: 0x16A34A)
    }

    static func statusColor(for pct: Double, scheme: ColorScheme) -> Color {
        if pct >= 95 { return danger(scheme) }
        if pct >= 80 { return warn(scheme) }
        return accent(scheme)
    }

    static func statusSoft(for pct: Double, scheme: ColorScheme) -> Color {
        if pct >= 95 { return dangerSoft(scheme) }
        if pct >= 80 { return warnSoft(scheme) }
        return accentSoft(scheme)
    }

    static func barGradient(for pct: Double, scheme: ColorScheme) -> LinearGradient {
        if pct >= 95 {
            return LinearGradient(colors: [Color(hex: 0xDC2626), Color(hex: 0xEF4444)], startPoint: .leading, endPoint: .trailing)
        }
        if pct >= 80 {
            return LinearGradient(colors: [Color(hex: 0xD97706), Color(hex: 0xF59E0B)], startPoint: .leading, endPoint: .trailing)
        }
        if scheme == .dark {
            return LinearGradient(colors: [Color(hex: 0x0D9488), Color(hex: 0x2DD4BF)], startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(colors: [Color(hex: 0x0F766E), Color(hex: 0x14B8A6)], startPoint: .leading, endPoint: .trailing)
    }
}

private enum WFormat {
    private static let decFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.groupingSeparator = ","
        return f
    }()

    private static let intFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.maximumFractionDigits = 0
        f.groupingSeparator = ","
        return f
    }()

    static func gbDecimal(_ value: Double) -> String {
        decFormatter.string(from: NSNumber(value: max(0, value))) ?? String(format: "%.2f", value)
    }

    static func gbInt(_ value: Double) -> String {
        intFormatter.string(from: NSNumber(value: max(0, value.rounded()))) ?? "\(Int(max(0, value)))"
    }

    static func relativeUpdate(_ date: Date) -> String {
        let diff = Date().timeIntervalSince(date)
        if diff < 60 { return "刚刚" }
        let min = Int(diff / 60)
        if min < 60 { return "\(min)分钟前" }
        let hr = min / 60
        if hr < 24 { return "\(hr)小时前" }
        return "待刷新"
    }
}

// MARK: - 主视图路由

struct TrafficWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    let entry: TrafficWidgetEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                switch family {
                case .systemSmall:
                    SmallPoolWidgetView(
                        pool: snapshot.pool(for: entry.selectedServer) ?? WidgetPoolSnapshot.previewPools[0],
                        scheme: colorScheme
                    )
                case .systemMedium:
                    MediumSplitWidgetView(
                        mainPool: snapshot.pool(for: "main") ?? WidgetPoolSnapshot.previewPools[0],
                        user: snapshot.userSummary(for: entry.selectedUsername),
                        updatedAt: snapshot.updatedAt,
                        scheme: colorScheme
                    )
                default:
                    MediumSplitWidgetView(
                        mainPool: snapshot.pool(for: "main") ?? WidgetPoolSnapshot.previewPools[0],
                        user: snapshot.userSummary(for: entry.selectedUsername),
                        updatedAt: snapshot.updatedAt,
                        scheme: colorScheme
                    )
                }
            } else {
                NotLoggedInWidgetView(family: family, scheme: colorScheme)
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [WTheme.bgTop(colorScheme), WTheme.bgBottom(colorScheme)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

// MARK: - 小号 Small

private struct SmallPoolWidgetView: View {
    let pool: WidgetPoolSnapshot
    let scheme: ColorScheme

    private var pct: Double { pool.percentage }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pool.shortLabel)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(WTheme.textPrimary(scheme))
                        .lineLimit(1)
                    Text(pool.throttled ? "已限速" : "本月已用")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(pool.throttled ? WTheme.danger(scheme) : WTheme.textMuted(scheme))
                }
                Spacer(minLength: 2)
                Text(String(format: "%.1f%%", pct))
                    .font(.system(size: 10.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(WTheme.statusColor(for: pct, scheme: scheme))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(WTheme.statusSoft(for: pct, scheme: scheme)))
            }

            Spacer(minLength: 8)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(WFormat.gbInt(pool.usedGB))
                        .font(.system(size: 28, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(WTheme.textPrimary(scheme))
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    Text("GB")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WTheme.textSecondary(scheme))
                }
                Text("/ \(WFormat.gbInt(pool.totalGB)) GB")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(WTheme.textMuted(scheme))
            }

            Spacer(minLength: 8)

            VStack(spacing: 7) {
                WidgetProgressBar(percentage: pct, height: 6, scheme: scheme)

                HStack {
                    Text("剩 \(WFormat.gbInt(pool.remainingGB))G")
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundStyle(WTheme.textMuted(scheme))
                    Spacer(minLength: 4)
                    Text("\(pool.daysLeft)天后重置")
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(WTheme.textSecondary(scheme))
                }
            }
        }
    }
}

// MARK: - 中号 Medium（方案 B：左日本主力池 + 右指定用户今日与最活跃 2 台设备）

private struct MediumSplitWidgetView: View {
    let mainPool: WidgetPoolSnapshot
    let user: WidgetUserSummary?
    let updatedAt: Date
    let scheme: ColorScheme

    private var pct: Double { mainPool.percentage }

    var body: some View {
        HStack(spacing: 13) {
            // 左侧：日本主力流量池
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .fill(WTheme.accentSoft(scheme))
                                .frame(width: 16, height: 16)
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(WTheme.accent(scheme))
                        }
                        Text("日本主力")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(WTheme.textPrimary(scheme))
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Text(String(format: "%.1f%%", pct))
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(WTheme.statusColor(for: pct, scheme: scheme))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(WTheme.statusSoft(for: pct, scheme: scheme)))
                    }
                    Text(mainPool.throttled ? "已限速" : "本月流量池")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(mainPool.throttled ? WTheme.danger(scheme) : WTheme.textMuted(scheme))
                }

                Spacer(minLength: 6)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(WFormat.gbInt(mainPool.usedGB))
                            .font(.system(size: 25, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(WTheme.textPrimary(scheme))
                            .minimumScaleFactor(0.72)
                            .lineLimit(1)
                        Text("GB")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(WTheme.textSecondary(scheme))
                    }
                    Text("/ \(WFormat.gbInt(mainPool.totalGB)) GB")
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(WTheme.textMuted(scheme))
                }

                Spacer(minLength: 6)

                VStack(spacing: 5.5) {
                    WidgetProgressBar(percentage: pct, height: 5.5, scheme: scheme)
                    HStack {
                        Text("剩 \(WFormat.gbInt(mainPool.remainingGB))G")
                            .font(.system(size: 9.5))
                            .monospacedDigit()
                            .foregroundStyle(WTheme.textMuted(scheme))
                        Spacer(minLength: 2)
                        Text("\(mainPool.daysLeft)天重置")
                            .font(.system(size: 9.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(WTheme.textSecondary(scheme))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // 中间分割线
            Rectangle()
                .fill(WTheme.divider(scheme))
                .frame(width: 1)
                .padding(.vertical, 2)

            // 右侧：指定用户今日用量 + 最活跃 2 台设备
            VStack(alignment: .leading, spacing: 0) {
                if let user {
                    // 用户头
                    HStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(WTheme.accentSoft(scheme))
                                .frame(width: 18, height: 18)
                            Text(user.avatarInitial)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(WTheme.accent(scheme))
                        }
                        Text(user.displayName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(WTheme.textPrimary(scheme))
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Text("今日主力")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(WTheme.textMuted(scheme))
                    }

                    Spacer(minLength: 4)

                    // 今日大数字
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(WFormat.gbDecimal(user.todayMainGB))
                            .font(.system(size: 24, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(WTheme.accent(scheme))
                            .minimumScaleFactor(0.72)
                            .lineLimit(1)
                        Text("GB")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(WTheme.textSecondary(scheme))
                    }

                    Spacer(minLength: 5)

                    // 今日最活跃 2 台设备
                    VStack(spacing: 4) {
                        if user.topDevices.isEmpty {
                            Text("暂无设备")
                                .font(.system(size: 10))
                                .foregroundStyle(WTheme.textMuted(scheme))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            ForEach(user.topDevices.prefix(2)) { dev in
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(dev.online ? WTheme.online(scheme) : WTheme.textMuted(scheme).opacity(0.5))
                                        .frame(width: 5.5, height: 5.5)
                                    Text(dev.displayName)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(WTheme.textSecondary(scheme))
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    Text("\(WFormat.gbDecimal(dev.todayMainGB))G")
                                        .font(.system(size: 10, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(WTheme.textPrimary(scheme))
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5.5)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(WTheme.subtle(scheme))
                    )

                    Spacer(minLength: 5)

                    // 底部在线设备数 + 更新时间
                    HStack {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(user.onlineDevices > 0 ? WTheme.online(scheme) : WTheme.textMuted(scheme).opacity(0.5))
                                .frame(width: 5.5, height: 5.5)
                            Text("在线 \(user.onlineDevices)/\(user.totalDevices) 台")
                                .font(.system(size: 9.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(WTheme.textSecondary(scheme))
                        }
                        Spacer(minLength: 2)
                        Text(WFormat.relativeUpdate(updatedAt))
                            .font(.system(size: 9.5))
                            .foregroundStyle(WTheme.textMuted(scheme))
                    }
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "person.crop.circle")
                            .font(.title3)
                            .foregroundStyle(WTheme.textMuted(scheme))
                        Text("暂无用户数据")
                            .font(.system(size: 11))
                            .foregroundStyle(WTheme.textMuted(scheme))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 未登录占位

private struct NotLoggedInWidgetView: View {
    let family: WidgetFamily
    let scheme: ColorScheme

    private var appGroupAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetConstants.appGroupID) != nil
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(WTheme.accentSoft(scheme))
                    .frame(width: 34, height: 34)
                Image(systemName: appGroupAvailable ? "waveform.path.ecg" : "exclamationmark.triangle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(appGroupAvailable ? WTheme.accent(scheme) : WTheme.warn(scheme))
            }
            Text("节点流量统计")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(WTheme.textPrimary(scheme))
            Text(
                appGroupAvailable
                    ? (family == .systemSmall ? "请先登录 App" : "请先打开 App 登录以同步流量数据")
                    : (family == .systemSmall ? "缺少共享权限" : "未检测到 App Group 权限，请在签名工具中启用并重签小组件")
            )
            .font(.system(size: 10.5))
            .foregroundStyle(WTheme.textMuted(scheme))
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 进度条

private struct WidgetProgressBar: View {
    let percentage: Double
    let height: CGFloat
    let scheme: ColorScheme

    private var clamped: Double { min(100, max(0, percentage)) }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(WTheme.track(scheme))
                if clamped > 0 {
                    Capsule()
                        .fill(WTheme.barGradient(for: clamped, scheme: scheme))
                        .frame(width: max(geo.size.width * clamped / 100, height))
                }
            }
        }
        .frame(height: height)
    }
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}
