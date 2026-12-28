import Foundation

struct MonthsResponse: Codable {
    let months: [String]
}

struct StatsResponse: Codable {
    let username: String
    let role: String
    let month: String
    let updatedAt: String?
    let pools: [String: PoolInfo]?
    let pool: PoolInfo?
    let summary: StatsSummary
    let summaries: [String: PoolSummary]?
    let devices: [DeviceItem]

    enum CodingKeys: String, CodingKey {
        case username
        case role
        case month
        case updatedAt = "updated_at"
        case pools
        case pool
        case summary
        case summaries
        case devices
    }

    /// 严格按顺序返回三个独立流量池（永不相加）
    var orderedPools: [(key: String, pool: PoolInfo)] {
        let keys = ["main", "night", "vultr"]
        if let pools {
            return keys.compactMap { key in
                guard let info = pools[key] else { return nil }
                return (key, info)
            }
        }
        if let pool {
            return [(pool.server, pool)]
        }
        return []
    }
}

struct StatsSummary: Codable {
    let todayGB: Double
    let monthGB: Double
    let onlineDevices: Int
    let totalDevices: Int

    enum CodingKeys: String, CodingKey {
        case todayGB = "today_gb"
        case monthGB = "month_gb"
        case onlineDevices = "online_devices"
        case totalDevices = "total_devices"
    }
}

struct PoolSummary: Codable {
    let todayGB: Double
    let monthGB: Double

    enum CodingKeys: String, CodingKey {
        case todayGB = "today_gb"
        case monthGB = "month_gb"
    }
}

struct PoolInfo: Codable, Identifiable {
    var id: String { server }

    let server: String
    let label: String
    let totalGB: Double
    let usedGB: Double
    let collectedGB: Double
    let baselineGB: Double
    let manualCalibrated: Bool
    let source: String
    let resetDay: Int
    let resetDate: String
    let daysLeft: Int

    // 官方来源可选字段
    let officialUsedGB: Double?
    let officialRemainingGB: Double?
    let officialResetAt: String?
    let officialFetchedAt: String?
    let throttled: Bool?

    // Vultr 可选账户金额（美元）
    let balance: Double?
    let pendingCharges: Double?

    enum CodingKeys: String, CodingKey {
        case server
        case label
        case totalGB = "total_gb"
        case usedGB = "used_gb"
        case collectedGB = "collected_gb"
        case baselineGB = "baseline_gb"
        case manualCalibrated = "manual_calibrated"
        case source
        case resetDay = "reset_day"
        case resetDate = "reset_date"
        case daysLeft = "days_left"
        case officialUsedGB = "official_used_gb"
        case officialRemainingGB = "official_remaining_gb"
        case officialResetAt = "official_reset_at"
        case officialFetchedAt = "official_fetched_at"
        case throttled
        case balance
        case pendingCharges = "pending_charges"
    }

    var isOfficial: Bool {
        source == "official"
    }

    var usagePercentage: Double {
        guard totalGB > 0 else { return 0 }
        return min(100, max(0, (usedGB / totalGB) * 100))
    }

    var remainingGB: Double {
        if let officialRemainingGB {
            return max(0, officialRemainingGB)
        }
        return max(0, totalGB - usedGB)
    }

    var accountDisplayName: String {
        server == "vultr" ? "Vultr 账户" : "666 账户"
    }

    var sourceBadgeText: String {
        if isOfficial {
            return "官方用量 · 5 分钟同步"
        }
        return "采集量"
    }
}

struct ServerUsage: Codable, Equatable {
    let todayGB: Double
    let monthGB: Double
    let uploadMonthGB: Double
    let downloadMonthGB: Double

    enum CodingKeys: String, CodingKey {
        case todayGB = "today_gb"
        case monthGB = "month_gb"
        case uploadMonthGB = "upload_month_gb"
        case downloadMonthGB = "download_month_gb"
    }

    static let zero = ServerUsage(todayGB: 0, monthGB: 0, uploadMonthGB: 0, downloadMonthGB: 0)
}

struct DeviceItem: Codable, Identifiable, Equatable {
    var id: String { deviceID }

    let deviceID: String
    let name: String
    let owner: String
    let lastSeen: String?
    let online: Bool
    let enabled: Bool
    let withHome: Bool
    let servers: [String: ServerUsage]

    enum CodingKeys: String, CodingKey {
        case deviceID = "device_id"
        case name
        case owner
        case lastSeen = "last_seen"
        case online
        case enabled
        case withHome = "with_home"
        case servers
    }

    var mainUsage: ServerUsage {
        servers["main"] ?? .zero
    }

    var nightUsage: ServerUsage {
        servers["night"] ?? .zero
    }

    var vultrUsage: ServerUsage {
        servers["vultr"] ?? .zero
    }

    var isEffectivelyOnline: Bool {
        online && enabled
    }
}

enum DeviceSortOption: String, CaseIterable, Identifiable {
    case month
    case today
    case lastSeen

    var id: String { rawValue }

    var title: String {
        switch self {
        case .month: return "按本月用量"
        case .today: return "按今日用量"
        case .lastSeen: return "按最后在线"
        }
    }
}
