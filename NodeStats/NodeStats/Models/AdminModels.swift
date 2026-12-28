import Foundation

struct AdminUserItem: Codable, Identifiable, Equatable {
    var id: String { username }

    let username: String
    let role: String
    let enabled: Bool
    let mustChangePassword: Bool
    let deviceCount: Int
    let monthGB: Double
    let monthGBNight: Double?

    var isAdmin: Bool {
        role == "admin"
    }

    var roleDisplayName: String {
        isAdmin ? "管理员" : "普通用户"
    }

    enum CodingKeys: String, CodingKey {
        case username
        case role
        case enabled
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
        case path
        case ok
    }
}

struct CreateDeviceResponse: Codable {
    let ok: Bool?
    let deviceID: String?
    let downloadURL: String?

    enum CodingKeys: String, CodingKey {
        case ok
        case deviceID = "device_id"
        case downloadURL = "download_url"
    }
}

struct SetPoolUsedResponse: Codable {
    let ok: Bool?
    let month: String?
    let server: String?
    let pool: PoolInfo?
}
