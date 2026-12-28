import Foundation

enum APIEndpoints {
    static let health = "/api/health"
    static let login = "/api/login"
    static let logout = "/api/logout"
    static let me = "/api/me"
    static let changePassword = "/api/change-password"
    static let months = "/api/months"
    static let stats = "/api/stats"
    static let deviceSubscription = "/api/device/subscription"
    static let deviceSubscriptionReset = "/api/device/subscription/reset"
    static let deviceRename = "/api/device/rename"

    static let adminUsers = "/api/admin/users"
    static let adminUserResetPassword = "/api/admin/users/reset-password"
    static let adminUserSetEnabled = "/api/admin/users/set-enabled"
    static let adminUserDelete = "/api/admin/users/delete"

    static let adminDeviceCreate = "/api/admin/device/create"
    static let adminDeviceAssign = "/api/admin/device/assign"
    static let adminDeviceSetEnabled = "/api/admin/device/set-enabled"
    static let adminDeviceDelete = "/api/admin/device/delete"
    static let adminDeviceConfig = "/api/admin/device/config"

    static let adminPoolSetUsed = "/api/admin/pool/set-used"
}
