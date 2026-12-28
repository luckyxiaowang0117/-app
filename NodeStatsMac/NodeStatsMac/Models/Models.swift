import Foundation

struct UserSession: Codable, Equatable {
    let username: String
    let role: String
    var mustChangePassword: Bool

    var isAdmin: Bool { role == "admin" }
    var roleDisplayName: String { isAdmin ? "管理员" : "普通用户" }

    enum CodingKeys: String, CodingKey {
        case username, role
        case mustChangePassword = "must_change_password"
    }
}

struct APIErrorResponse: Codable {
    let error: String?
    let lockedUntil: String?
    let mustChangePassword: Bool?

    enum CodingKeys: String, CodingKey {
        case error
        case lockedUntil = "locked_until"
        case mustChangePassword = "must_change_password"
    }
}

struct HealthResponse: Codable { let ok: Bool }
struct OKResponse: Codable { let ok: Bool? }
struct MonthsResponse: Codable { let months: [String] }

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
        case username, role, month, pools, pool, summary, summaries, devices
        case updatedAt = "updated_at"
    }

    var orderedPools: [(key: String, pool: PoolInfo)] {
        let keys = ["main", "night", "vultr"]
        if let pools { return keys.compactMap { k in pools[k].map { (k, $0) } } }
        if let pool { return [(pool.server, pool)] }
        return []
    }

    var mainPool: PoolInfo? { pools?["main"] ?? pool }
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

    let officialUsedGB: Double?
    let officialRemainingGB: Double?
    let officialResetAt: String?
    let officialFetchedAt: String?
    let throttled: Bool?

    let balance: Double?
    let pendingCharges: Double?

    enum CodingKeys: String, CodingKey {
        case server, label, source, throttled, balance
        case totalGB = "total_gb"
        case usedGB = "used_gb"
        case collectedGB = "collected_gb"
        case baselineGB = "baseline_gb"
        case manualCalibrated = "manual_calibrated"
        case resetDay = "reset_day"
        case resetDate = "reset_date"
        case daysLeft = "days_left"
        case officialUsedGB = "official_used_gb"
        case officialRemainingGB = "official_remaining_gb"
        case officialResetAt = "official_reset_at"
        case officialFetchedAt = "official_fetched_at"
        case pendingCharges = "pending_charges"
    }

    var isOfficial: Bool { source == "official" }
    var usagePercentage: Double {
        guard totalGB > 0 else { return 0 }
        return min(100, max(0, (usedGB / totalGB) * 100))
    }
    var remainingPercentage: Double {
        max(0, 100 - usagePercentage)
    }
    var remainingGB: Double {
        if let officialRemainingGB { return max(0, officialRemainingGB) }
        return max(0, totalGB - usedGB)
    }
    var shortLabel: String {
        switch server {
        case "main": return "日本主力"
        case "night": return "临时节点"
        case "vultr": return "店内 Vultr"
        default: return label
        }
    }
    var accountDisplayName: String { server == "vultr" ? "Vultr 账户" : "666 账户" }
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
        case name, owner, online, enabled, servers
        case lastSeen = "last_seen"
        case withHome = "with_home"
    }

    var mainUsage: ServerUsage { servers["main"] ?? .zero }
    var nightUsage: ServerUsage { servers["night"] ?? .zero }
    var vultrUsage: ServerUsage { servers["vultr"] ?? .zero }
    var isEffectivelyOnline: Bool { online && enabled }
}

struct AdminUserItem: Codable, Identifiable, Equatable {
    var id: String { username }

    let username: String
    let role: String
    let enabled: Bool
    let mustChangePassword: Bool
    let deviceCount: Int
    let monthGB: Double
    let monthGBNight: Double?

    var isAdmin: Bool { role == "admin" }
    var roleDisplayName: String { isAdmin ? "管理员" : "普通用户" }

    enum CodingKeys: String, CodingKey {
        case username, role, enabled
        case mustChangePassword = "must_change_password"
        case deviceCount = "device_count"
        case monthGB = "month_gb"
        case monthGBNight = "month_gb_night"
    }
}

struct SubscriptionResponse: Codable {
    let deviceID: String?
    let path: String?
    let ok: Bool?

    enum CodingKeys: String, CodingKey {
        case deviceID = "device_id"
        case path, ok
    }
}

struct CreateDeviceResponse: Codable {
    let ok: Bool?
    let deviceID: String?

    enum CodingKeys: String, CodingKey {
        case ok
        case deviceID = "device_id"
    }
}

enum DeviceSortOption: String, CaseIterable, Identifiable {
    case month, today, lastSeen
    var id: String { rawValue }
    var title: String {
        switch self {
        case .month: return "按本月用量"
        case .today: return "按今日用量"
        case .lastSeen: return "按最后在线"
        }
    }
}
