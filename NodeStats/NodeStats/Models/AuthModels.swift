import Foundation

struct UserSession: Codable, Equatable {
    let username: String
    let role: String
    var mustChangePassword: Bool

    var isAdmin: Bool {
        role == "admin"
    }

    var roleDisplayName: String {
        isAdmin ? "管理员" : "普通用户"
    }

    enum CodingKeys: String, CodingKey {
        case username
        case role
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

struct HealthResponse: Codable {
    let ok: Bool
}

struct OKResponse: Codable {
    let ok: Bool?
}
