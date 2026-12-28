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
