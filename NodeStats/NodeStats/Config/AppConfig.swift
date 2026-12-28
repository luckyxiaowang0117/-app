import Foundation

enum AppConfig {
    /// 固定后端基础地址（仅 HTTPS）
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
    static let rememberUsernameKey = "node_stats_last_username"
    static let appearanceModeKey = "node_stats_appearance_mode"
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case dark
    case light
    case system

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dark: return "深色"
        case .light: return "浅色"
        case .system: return "跟随系统"
        }
    }
}
