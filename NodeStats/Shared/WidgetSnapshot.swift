import Foundation

enum WidgetConstants {
    static let defaultAppGroupID = "group.top.xiaowangyzq.nodestats"
    static let baseURLString = "https://stats.xiaowangyzq.top:8443"
    static let snapshotKey = "node_stats_widget_snapshot_v1"
    static let widgetKind = "NodeStatsTrafficWidget"

    static let allUsersID = "__ALL__"

    /// 后台自动刷新间隔：30 分钟（兼顾 iOS WidgetKit 每日预算与数据时效）
    static let autoRefreshIntervalMinutes = 30
    /// 网络临时失败时的重试间隔：15 分钟
    static let retryIntervalMinutes = 15

    /// 动态解析当前签名实际生效的 App Group ID（兼容万能签 / 轻松签 / Xcode 自签 / 模拟器）。
    /// 优先级：默认组可用 → 从 embedded.mobileprovision 读取证书允许的第一条可用 App Group。
    static let appGroupID: String = {
        let fm = FileManager.default
        if fm.containerURL(forSecurityApplicationGroupIdentifier: defaultAppGroupID) != nil {
            return defaultAppGroupID
        }
        if let provisioned = readProvisionedAppGroups() {
            for groupID in provisioned {
                if fm.containerURL(forSecurityApplicationGroupIdentifier: groupID) != nil {
                    return groupID
                }
            }
            if let first = provisioned.first {
                return first
            }
        }
        return defaultAppGroupID
    }()

    private static func readProvisionedAppGroups() -> [String]? {
        // 先检查自身 Bundle（主 App / Widget 扩展），再尝试从主 App Bundle 回退读取
        var urls: [URL] = []
        if let own = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") {
            urls.append(own)
        }
        let parentApp = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("embedded.mobileprovision")
        if FileManager.default.fileExists(atPath: parentApp.path) {
            urls.append(parentApp)
        }

        for url in urls {
            guard let data = try? Data(contentsOf: url),
                  let content = String(data: data, encoding: .isoLatin1),
                  let startRange = content.range(of: "<?xml"),
                  let endRange = content.range(of: "</plist>") else {
                continue
            }
            let xmlString = String(content[startRange.lowerBound..<endRange.upperBound])
            guard let xmlData = xmlString.data(using: .utf8),
                  let plist = try? PropertyListSerialization.propertyList(from: xmlData, format: nil) as? [String: Any],
                  let entitlements = plist["Entitlements"] as? [String: Any],
                  let groups = entitlements["com.apple.security.application-groups"] as? [String],
                  !groups.isEmpty else {
                continue
            }
            return groups
        }
        return nil
    }
}

struct WidgetPoolSnapshot: Codable, Identifiable, Equatable {
    var id: String { server }

    let server: String
    let shortLabel: String
    let usedGB: Double
    let totalGB: Double
    let remainingGB: Double
    let daysLeft: Int
    let throttled: Bool

    var percentage: Double {
        guard totalGB > 0 else { return 0 }
        return min(100, max(0, (usedGB / totalGB) * 100))
    }

    static let previewPools: [WidgetPoolSnapshot] = [
        WidgetPoolSnapshot(server: "main", shortLabel: "日本主力", usedGB: 412.68, totalGB: 2048, remainingGB: 1635.32, daysLeft: 30, throttled: false),
        WidgetPoolSnapshot(server: "night", shortLabel: "临时节点", usedGB: 238.15, totalGB: 1024, remainingGB: 785.85, daysLeft: 29, throttled: false),
        WidgetPoolSnapshot(server: "vultr", shortLabel: "店内 Vultr", usedGB: 684.50, totalGB: 2048, remainingGB: 1363.50, daysLeft: 20, throttled: false)
    ]
}

struct WidgetDeviceActivity: Codable, Identifiable, Equatable {
    var id: String { deviceID }

    let deviceID: String
    let displayName: String
    let todayMainGB: Double
    let online: Bool
}

struct WidgetUserSummary: Codable, Identifiable, Equatable {
    var id: String { username }

    /// 真实用户名，或 `WidgetConstants.allUsersID` 表示全部用户
    let username: String
    let displayName: String
    let todayMainGB: Double
    let onlineDevices: Int
    let totalDevices: Int
    let topDevices: [WidgetDeviceActivity]

    var avatarInitial: String {
        if username == WidgetConstants.allUsersID {
            return "全"
        }
        return String(displayName.prefix(1)).uppercased()
    }

    static let previewUsers: [WidgetUserSummary] = [
        WidgetUserSummary(
            username: "xiaowang",
            displayName: "xiaowang",
            todayMainGB: 2.24,
            onlineDevices: 2,
            totalDevices: 7,
            topDevices: [
                WidgetDeviceActivity(deviceID: "dev-01", displayName: "Mac-M6", todayMainGB: 1.24, online: true),
                WidgetDeviceActivity(deviceID: "dev-03", displayName: "iPhone 15pro", todayMainGB: 0.58, online: true)
            ]
        ),
        WidgetUserSummary(
            username: WidgetConstants.allUsersID,
            displayName: "全部用户",
            todayMainGB: 3.21,
            onlineDevices: 5,
            totalDevices: 15,
            topDevices: [
                WidgetDeviceActivity(deviceID: "dev-01", displayName: "Mac-M6", todayMainGB: 1.24, online: true),
                WidgetDeviceActivity(deviceID: "dev-03", displayName: "iPhone 15pro", todayMainGB: 0.58, online: true)
            ]
        )
    ]
}

struct WidgetSnapshot: Codable, Equatable {
    let updatedAt: Date
    let onlineDevices: Int
    let totalDevices: Int
    let pools: [WidgetPoolSnapshot]
    let users: [WidgetUserSummary]
    let defaultUsername: String?

    init(
        updatedAt: Date,
        onlineDevices: Int,
        totalDevices: Int,
        pools: [WidgetPoolSnapshot],
        users: [WidgetUserSummary] = [],
        defaultUsername: String? = nil
    ) {
        self.updatedAt = updatedAt
        self.onlineDevices = onlineDevices
        self.totalDevices = totalDevices
        self.pools = pools
        self.users = users
        self.defaultUsername = defaultUsername
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        self.onlineDevices = try c.decode(Int.self, forKey: .onlineDevices)
        self.totalDevices = try c.decode(Int.self, forKey: .totalDevices)
        self.pools = try c.decode([WidgetPoolSnapshot].self, forKey: .pools)
        self.users = try c.decodeIfPresent([WidgetUserSummary].self, forKey: .users) ?? []
        self.defaultUsername = try c.decodeIfPresent(String.self, forKey: .defaultUsername)
    }

    func pool(for server: String) -> WidgetPoolSnapshot? {
        pools.first { $0.server == server } ?? pools.first
    }

    func userSummary(for username: String?) -> WidgetUserSummary? {
        if let username, let matched = users.first(where: { $0.username == username }) {
            return matched
        }
        if let defaultUsername, let matched = users.first(where: { $0.username == defaultUsername }) {
            return matched
        }
        return users.first
    }

    static let preview = WidgetSnapshot(
        updatedAt: Date(),
        onlineDevices: 5,
        totalDevices: 15,
        pools: WidgetPoolSnapshot.previewPools,
        users: WidgetUserSummary.previewUsers,
        defaultUsername: "xiaowang"
    )
}

enum WidgetDataStore {
    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: WidgetConstants.appGroupID)
    }

    static func save(_ snapshot: WidgetSnapshot) {
        guard let defaults else { return }
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: WidgetConstants.snapshotKey)
        }
    }

    static func load() -> WidgetSnapshot? {
        guard let defaults,
              let data = defaults.data(forKey: WidgetConstants.snapshotKey) else {
            return nil
        }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func clear() {
        defaults?.removeObject(forKey: WidgetConstants.snapshotKey)
    }
}

enum WidgetRefreshInterval: Int, CaseIterable, Identifiable, Codable {
    case m15 = 15
    case m30 = 30
    case h1 = 60
    case h2 = 120
    case h6 = 360

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .m15: return "15 分钟"
        case .m30: return "30 分钟"
        case .h1: return "1 小时"
        case .h2: return "2 小时"
        case .h6: return "6 小时"
        }
    }

    static func sanitized(_ minutes: Int) -> WidgetRefreshInterval {
        WidgetRefreshInterval(rawValue: minutes) ?? .m30
    }
}

enum DeviceKind: String, CaseIterable, Identifiable, Codable {
    case iphone
    case android
    case mac
    case windows
    case other

    var id: String { rawValue }

    static let selectableCases: [DeviceKind] = [.iphone, .android, .mac, .windows]

    var label: String {
        switch self {
        case .iphone: return "苹果手机"
        case .android: return "安卓手机"
        case .mac: return "Mac 电脑"
        case .windows: return "Windows"
        case .other: return "其他设备"
        }
    }

    var shortLabel: String {
        switch self {
        case .iphone: return "苹果手机"
        case .android: return "安卓手机"
        case .mac: return "Mac"
        case .windows: return "Windows"
        case .other: return "其他"
        }
    }

    var symbolName: String {
        switch self {
        case .iphone: return "iphone"
        case .android: return "smartphone"
        case .mac: return "laptopcomputer"
        case .windows: return "pc"
        case .other: return "desktopcomputer"
        }
    }

    static func infer(from name: String) -> DeviceKind {
        let s = name.lowercased()
        if s.contains("iphone") || s.contains("ios") || s.contains("苹果") {
            return .iphone
        }
        let androidKeys = ["android", "安卓", "小米", "xiaomi", "redmi", "huawei", "华为", "荣耀", "honor", "oppo", "vivo", "oneplus", "一加", "pixel", "samsung", "三星"]
        if androidKeys.contains(where: { s.contains($0) }) {
            return .android
        }
        if s.contains("mac") || s.contains("macbook") || s.contains("imac") || s.contains("macmini") || s.range(of: "\\bm[1-6]\\b", options: .regularExpression) != nil {
            return .mac
        }
        let winKeys = ["win", "windows", "pc", "台式", "笔记本", "笔电", "desktop", "laptop", "thinkpad", "办公本"]
        if winKeys.contains(where: { s.contains($0) }) {
            return .windows
        }
        return .other
    }
}

struct WidgetPreferences: Codable, Equatable {
    /// 小号显示的流量池：main / night / vultr
    var smallPoolServer: String
    /// 中号统计的用户名；nil 表示默认跟随当前登录用户
    var mediumUsername: String?
    /// 外观模式：dark / light / system（默认跟随 App 的默认深色）
    var appearanceMode: String
    /// 主 App 与小组件共用的自动刷新间隔（分钟）
    var refreshIntervalMinutes: Int
    /// 流量概览是否显示「到期不再续订」节点（临时节点 / 店内 Vultr）
    var showRetiringNodes: Bool
    /// 手动指定的设备类型覆盖表：device_id -> DeviceKind.rawValue
    var deviceTypeOverrides: [String: String]

    init(
        smallPoolServer: String = "main",
        mediumUsername: String? = nil,
        appearanceMode: String = "dark",
        refreshIntervalMinutes: Int = WidgetRefreshInterval.m30.rawValue,
        showRetiringNodes: Bool = true,
        deviceTypeOverrides: [String: String] = [:]
    ) {
        self.smallPoolServer = smallPoolServer
        self.mediumUsername = mediumUsername
        self.appearanceMode = appearanceMode
        self.refreshIntervalMinutes = WidgetRefreshInterval.sanitized(refreshIntervalMinutes).rawValue
        self.showRetiringNodes = showRetiringNodes
        self.deviceTypeOverrides = deviceTypeOverrides
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.smallPoolServer = try c.decodeIfPresent(String.self, forKey: .smallPoolServer) ?? "main"
        self.mediumUsername = try c.decodeIfPresent(String.self, forKey: .mediumUsername)
        self.appearanceMode = try c.decodeIfPresent(String.self, forKey: .appearanceMode) ?? "dark"
        let rawInterval = try c.decodeIfPresent(Int.self, forKey: .refreshIntervalMinutes) ?? WidgetRefreshInterval.m30.rawValue
        self.refreshIntervalMinutes = WidgetRefreshInterval.sanitized(rawInterval).rawValue
        self.showRetiringNodes = try c.decodeIfPresent(Bool.self, forKey: .showRetiringNodes) ?? true
        self.deviceTypeOverrides = try c.decodeIfPresent([String: String].self, forKey: .deviceTypeOverrides) ?? [:]
    }

    static let `default` = WidgetPreferences(
        smallPoolServer: "main",
        mediumUsername: nil,
        appearanceMode: "dark",
        refreshIntervalMinutes: WidgetRefreshInterval.m30.rawValue,
        showRetiringNodes: true,
        deviceTypeOverrides: [:]
    )
}

enum WidgetPreferencesStore {
    private static let key = "node_stats_widget_preferences_v1"

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: WidgetConstants.appGroupID)
    }

    static func save(_ prefs: WidgetPreferences) {
        guard let defaults else { return }
        if let data = try? JSONEncoder().encode(prefs) {
            defaults.set(data, forKey: key)
        }
    }

    static func load() -> WidgetPreferences {
        guard let defaults,
              let data = defaults.data(forKey: key),
              let prefs = try? JSONDecoder().decode(WidgetPreferences.self, from: data) else {
            return .default
        }
        return prefs
    }
}

/// 在 App Group 私有容器内安全共享 session Cookie 值（不依赖固定 TeamID 前缀，兼容模拟器与自签）。
/// 使用 iOS 文件保护属性 `.completeUntilFirstUserAuthentication`，锁屏解锁后后台小组件仍可读取。
enum SharedSessionStore {
    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: WidgetConstants.appGroupID)?
            .appendingPathComponent(".session_token", isDirectory: false)
    }

    static func save(sessionValue: String) {
        guard let url = fileURL, !sessionValue.isEmpty else { return }
        let data = Data(sessionValue.utf8)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func load() -> String? {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url),
              let value = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    static func clear() {
        guard let url = fileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
