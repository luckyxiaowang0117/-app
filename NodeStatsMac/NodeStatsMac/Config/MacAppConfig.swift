import Foundation

enum MacAppConfig {
    static let baseURLString = "https://stats.xiaowangyzq.top:8443"

    static var baseURL: URL {
        guard let url = URL(string: baseURLString), url.scheme == "https" else {
            fatalError("基础地址必须为有效的 HTTPS URL")
        }
        return url
    }

    static var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    static let requestTimeout: TimeInterval = 20
    static let rememberUsernameKey = "nodestats_mac_last_username"
    static let appearanceModeKey = "nodestats_mac_appearance_mode"
    static let menuBarStyleKey = "nodestats_mac_menubar_style"
    static let showRetiringNodesKey = "nodestats_mac_show_retiring_nodes"
    static let deviceTypeOverridesKey = "nodestats_mac_device_type_overrides"
    static let autoRefreshIntervalSeconds: TimeInterval = 300
}

enum MacAppearanceMode: String, CaseIterable, Identifiable {
    case dark, light, system
    var id: String { rawValue }
    var label: String {
        switch self {
        case .dark: return "深色"
        case .light: return "浅色"
        case .system: return "跟随系统"
        }
    }
}

enum MenuBarDisplayStyle: String, CaseIterable, Identifiable {
    case iconAndRemainingPercent
    case iconOnly
    case dualLine

    var id: String { rawValue }

    var label: String {
        switch self {
        case .iconAndRemainingPercent: return "图标 + 剩余%"
        case .iconOnly: return "仅图标"
        case .dualLine: return "双行紧凑"
        }
    }
}

enum MacDeviceKind: String, CaseIterable, Identifiable, Codable {
    case iphone
    case android
    case mac
    case windows
    case other

    var id: String { rawValue }

    static let selectableCases: [MacDeviceKind] = [.iphone, .android, .mac, .windows]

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

    static func infer(from name: String) -> MacDeviceKind {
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
