import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case network(String)
    case unauthorized(String)
    case forbidden(String, mustChangePassword: Bool)
    case locked(String, lockedUntil: Date?)
    case server(status: Int, message: String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "请求地址无效"
        case .network(let msg):
            return msg
        case .unauthorized(let msg):
            return msg
        case .forbidden(let msg, _):
            return msg
        case .locked(let msg, _):
            return msg
        case .server(_, let msg):
            return msg
        case .decoding(let msg):
            return msg
        }
    }
}

final class APIClient {
    static let shared = APIClient()

    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    var onUnauthorized: (() -> Void)?
    var onMustChangePassword: (() -> Void)?

    private init() {
        let cookieStorage = HTTPCookieStorage.shared
        cookieStorage.cookieAcceptPolicy = .always

        let config = URLSessionConfiguration.default
        config.httpCookieStorage = cookieStorage
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = AppConfig.requestTimeout
        config.timeoutIntervalForResource = AppConfig.requestTimeout * 2
        config.requestCachePolicy = .reloadIgnoringLocalCacheData

        self.session = URLSession(configuration: config)
        self.decoder = JSONDecoder()
        self.encoder = JSONEncoder()
    }

    // MARK: - Cookie 管理

    func hasValidSessionCookie() -> Bool {
        let storage = HTTPCookieStorage.shared
        guard let host = AppConfig.baseURL.host,
              let cookies = storage.cookies else {
            return false
        }
        let now = Date()
        return cookies.contains { cookie in
            let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            let hostMatches = host == domain || host.hasSuffix(".\(domain)") || domain.contains(host)
            let notExpired = cookie.expiresDate == nil || cookie.expiresDate! > now
            return hostMatches && cookie.name == "session" && !cookie.value.isEmpty && notExpired
        }
    }

    func syncSessionCookieToSharedStore() {
        let storage = HTTPCookieStorage.shared
        guard let host = AppConfig.baseURL.host,
              let cookies = storage.cookies else {
            return
        }
        let now = Date()
        let match = cookies.first { cookie in
            let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            let hostMatches = host == domain || host.hasSuffix(".\(domain)") || domain.contains(host)
            let notExpired = cookie.expiresDate == nil || cookie.expiresDate! > now
            return hostMatches && cookie.name == "session" && !cookie.value.isEmpty && notExpired
        }
        if let value = match?.value {
            SharedSessionStore.save(sessionValue: value)
        }
    }

    func clearSessionCookies() {
        let storage = HTTPCookieStorage.shared
        let host = AppConfig.baseURL.host
        let cookies = storage.cookies ?? []
        for cookie in cookies {
            if let host, cookie.domain.contains(host) || host.contains(cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))) {
                storage.deleteCookie(cookie)
            }
        }
        SharedSessionStore.clear()
    }

    func fullSubscriptionURL(path: String) -> String {
        if path.hasPrefix("https://") {
            return path
        }
        let normalized = path.hasPrefix("/") ? path : "/\(path)"
        return AppConfig.baseURLString + normalized
    }

    // MARK: - 通用 JSON 请求

    func request<T: Decodable>(
        _ path: String,
        method: String = "GET",
        queryItems: [URLQueryItem]? = nil,
        body: Encodable? = nil,
        timeout: TimeInterval? = nil,
        skipAuthRedirect: Bool = false,
        skipForcePWRedirect: Bool = false,
        mayRestart: Bool = false
    ) async throws -> T {
        let (data, _) = try await performRaw(
            path,
            method: method,
            queryItems: queryItems,
            body: body,
            timeout: timeout,
            skipAuthRedirect: skipAuthRedirect,
            skipForcePWRedirect: skipForcePWRedirect,
            mayRestart: mayRestart
        )

        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding("数据解析失败：\(error.localizedDescription)")
        }
    }

    func requestRawData(
        _ path: String,
        method: String = "GET",
        queryItems: [URLQueryItem]? = nil,
        skipAuthRedirect: Bool = false
    ) async throws -> (Data, HTTPURLResponse) {
        try await performRaw(
            path,
            method: method,
            queryItems: queryItems,
            body: nil,
            timeout: nil,
            skipAuthRedirect: skipAuthRedirect,
            skipForcePWRedirect: false,
            mayRestart: false
        )
    }

    private func buildURL(path: String, queryItems: [URLQueryItem]?) throws -> URL {
        guard var components = URLComponents(url: AppConfig.baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.path = path
        if let queryItems, !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw APIError.invalidURL
        }
        return url
    }

    private func performRaw(
        _ path: String,
        method: String,
        queryItems: [URLQueryItem]?,
        body: Encodable?,
        timeout: TimeInterval?,
        skipAuthRedirect: Bool,
        skipForcePWRedirect: Bool,
        mayRestart: Bool
    ) async throws -> (Data, HTTPURLResponse) {
        let url = try buildURL(path: path, queryItems: queryItems)
        var req = URLRequest(url: url, timeoutInterval: timeout ?? AppConfig.requestTimeout)
        req.httpMethod = method
        req.assumesHTTP3Capable = false
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("NodeStats-iOS/\(AppConfig.appVersion)", forHTTPHeaderField: "User-Agent")

        if let body {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try encoder.encode(AnyEncodable(body))
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch is CancellationError {
            throw CancellationError()
        } catch let urlError as URLError {
            if urlError.code == .cancelled {
                throw CancellationError()
            }
            if urlError.code == .notConnectedToInternet || urlError.code == .networkConnectionLost {
                if mayRestart {
                    throw APIError.network("请求中断，可能因节点正在短暂重启。请稍后刷新确认结果。")
                }
                throw APIError.network("网络不可用，请检查网络连接后重试。")
            } else if urlError.code == .timedOut {
                if mayRestart {
                    throw APIError.network("请求超时，节点可能正在重启。请稍后刷新确认结果。")
                }
                throw APIError.network("请求超时，请检查网络或稍后重试。")
            }
            throw APIError.network(mayRestart ? "请求中断，可能因节点正在短暂重启。请稍后刷新确认结果。" : "网络请求失败：\(urlError.localizedDescription)")
        } catch {
            if (error as NSError).code == NSURLErrorCancelled {
                throw CancellationError()
            }
            throw APIError.network("网络请求失败：\(error.localizedDescription)")
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.network("服务器返回了无效响应")
        }

        if (200...299).contains(http.statusCode) {
            return (data, http)
        }

        let errorPayload = try? decoder.decode(APIErrorResponse.self, from: data)
        let message = errorPayload?.error?.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = "请求失败（HTTP \(http.statusCode)）"
        let displayMessage = (message?.isEmpty == false) ? message! : fallback

        if http.statusCode == 401 {
            if !skipAuthRedirect {
                await MainActor.run {
                    self.onUnauthorized?()
                }
            }
            throw APIError.unauthorized(displayMessage)
        }

        if http.statusCode == 423 {
            let until = Formatting.parseISO(errorPayload?.lockedUntil)
            throw APIError.locked(displayMessage, lockedUntil: until)
        }

        if http.statusCode == 403 {
            let mustChange = errorPayload?.mustChangePassword == true
                || displayMessage.contains("修改密码")
                || displayMessage.contains("改密")
            if mustChange && !skipForcePWRedirect {
                await MainActor.run {
                    self.onMustChangePassword?()
                }
            }
            throw APIError.forbidden(displayMessage, mustChangePassword: mustChange)
        }

        throw APIError.server(status: http.statusCode, message: displayMessage)
    }

    // MARK: - 业务接口封装

    func checkHealth() async throws -> HealthResponse {
        try await request(APIEndpoints.health, skipAuthRedirect: true, skipForcePWRedirect: true)
    }

    func fetchMe(timeout: TimeInterval = 8) async throws -> UserSession {
        let session: UserSession = try await request(APIEndpoints.me, timeout: timeout, skipAuthRedirect: true, skipForcePWRedirect: true)
        syncSessionCookieToSharedStore()
        return session
    }

    func login(username: String, password: String) async throws -> UserSession {
        struct Payload: Encodable {
            let username: String
            let password: String
        }
        let session: UserSession = try await request(
            APIEndpoints.login,
            method: "POST",
            body: Payload(username: username, password: password),
            skipAuthRedirect: true,
            skipForcePWRedirect: true
        )
        syncSessionCookieToSharedStore()
        return session
    }

    func logout() async {
        do {
            let _: OKResponse = try await request(
                APIEndpoints.logout,
                method: "POST",
                skipAuthRedirect: true,
                skipForcePWRedirect: true
            )
        } catch {
            // 无论后端是否可达，本地均清除会话 Cookie
        }
        clearSessionCookies()
    }

    func changePassword(oldPassword: String, newPassword: String) async throws {
        struct Payload: Encodable {
            let old_password: String
            let new_password: String
        }
        let _: OKResponse = try await request(
            APIEndpoints.changePassword,
            method: "POST",
            body: Payload(old_password: oldPassword, new_password: newPassword),
            skipForcePWRedirect: true
        )
    }

    func fetchMonths() async throws -> [String] {
        let res: MonthsResponse = try await request(APIEndpoints.months)
        return res.months
    }

    func fetchStats(month: String?) async throws -> StatsResponse {
        var items: [URLQueryItem]?
        if let month, !month.isEmpty {
            items = [URLQueryItem(name: "month", value: month)]
        }
        return try await request(APIEndpoints.stats, queryItems: items)
    }

    func fetchSubscription(deviceID: String) async throws -> String {
        let res: SubscriptionResponse = try await request(
            APIEndpoints.deviceSubscription,
            queryItems: [URLQueryItem(name: "device_id", value: deviceID)]
        )
        guard let path = res.path, !path.isEmpty else {
            throw APIError.server(status: 500, message: "未获取到订阅链接")
        }
        return fullSubscriptionURL(path: path)
    }

    func resetSubscription(deviceID: String) async throws -> String {
        struct Payload: Encodable {
            let device_id: String
        }
        let res: SubscriptionResponse = try await request(
            APIEndpoints.deviceSubscriptionReset,
            method: "POST",
            body: Payload(device_id: deviceID),
            mayRestart: true
        )
        // 后端实际返回 {device_id, path}；若仅返回 {ok:true} 则再拉一次订阅链接
        if let path = res.path, !path.isEmpty {
            return fullSubscriptionURL(path: path)
        }
        return try await fetchSubscription(deviceID: deviceID)
    }

    func renameDevice(deviceID: String, name: String) async throws {
        struct Payload: Encodable {
            let device_id: String
            let name: String
        }
        let _: OKResponse = try await request(
            APIEndpoints.deviceRename,
            method: "POST",
            body: Payload(device_id: deviceID, name: name)
        )
    }

    // MARK: - 管理员接口

    func fetchAdminUsers() async throws -> [AdminUserItem] {
        try await request(APIEndpoints.adminUsers)
    }

    func createUser(username: String, role: String) async throws {
        struct Payload: Encodable {
            let username: String
            let role: String
        }
        let _: OKResponse = try await request(
            APIEndpoints.adminUsers,
            method: "POST",
            body: Payload(username: username, role: role)
        )
    }

    func resetUserPassword(username: String) async throws {
        struct Payload: Encodable {
            let username: String
        }
        let _: OKResponse = try await request(
            APIEndpoints.adminUserResetPassword,
            method: "POST",
            body: Payload(username: username)
        )
    }

    func setUserEnabled(username: String, enabled: Bool) async throws {
        struct Payload: Encodable {
            let username: String
            let enabled: Bool
        }
        let _: OKResponse = try await request(
            APIEndpoints.adminUserSetEnabled,
            method: "POST",
            body: Payload(username: username, enabled: enabled),
            mayRestart: true
        )
    }

    func deleteUser(username: String) async throws {
        struct Payload: Encodable {
            let username: String
        }
        let _: OKResponse = try await request(
            APIEndpoints.adminUserDelete,
            method: "POST",
            body: Payload(username: username),
            mayRestart: true
        )
    }

    func createDevice(username: String, name: String, withHome: Bool) async throws -> String? {
        struct Payload: Encodable {
            let username: String
            let name: String
            let with_home: Bool
        }
        let res: CreateDeviceResponse = try await request(
            APIEndpoints.adminDeviceCreate,
            method: "POST",
            body: Payload(username: username, name: name, with_home: withHome),
            mayRestart: true
        )
        return res.deviceID
    }

    func assignDevice(deviceID: String, username: String) async throws {
        struct Payload: Encodable {
            let device_id: String
            let username: String
        }
        let _: OKResponse = try await request(
            APIEndpoints.adminDeviceAssign,
            method: "POST",
            body: Payload(device_id: deviceID, username: username)
        )
    }

    func setDeviceEnabled(deviceID: String, enabled: Bool) async throws {
        struct Payload: Encodable {
            let device_id: String
            let enabled: Bool
        }
        let _: OKResponse = try await request(
            APIEndpoints.adminDeviceSetEnabled,
            method: "POST",
            body: Payload(device_id: deviceID, enabled: enabled),
            mayRestart: true
        )
    }

    func deleteDevice(deviceID: String) async throws {
        struct Payload: Encodable {
            let device_id: String
        }
        let _: OKResponse = try await request(
            APIEndpoints.adminDeviceDelete,
            method: "POST",
            body: Payload(device_id: deviceID),
            mayRestart: true
        )
    }

    func setPoolUsed(server: String, month: String, usedGB: Double) async throws -> SetPoolUsedResponse {
        struct Payload: Encodable {
            let server: String
            let month: String
            let used_gb: Double
        }
        return try await request(
            APIEndpoints.adminPoolSetUsed,
            method: "POST",
            body: Payload(server: server, month: month, used_gb: usedGB)
        )
    }

    /// 下载 Clash YAML 配置到临时目录，返回本地文件 URL 供系统分享/存储
    func downloadDeviceConfigFile(deviceID: String, fallbackName: String) async throws -> URL {
        let (data, http) = try await requestRawData(
            APIEndpoints.adminDeviceConfig,
            queryItems: [URLQueryItem(name: "device_id", value: deviceID)]
        )
        let filename = extractFilename(from: http.value(forHTTPHeaderField: "Content-Disposition"))
            ?? sanitizeFilename("VPS-\(fallbackName).yaml")
        let tempDir = FileManager.default.temporaryDirectory
        let fileURL = tempDir.appendingPathComponent(filename)
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    private func extractFilename(from disposition: String?) -> String? {
        guard let disposition else { return nil }
        if let range = disposition.range(of: "filename*=UTF-8''", options: .caseInsensitive) {
            let encoded = String(disposition[range.upperBound...])
                .components(separatedBy: ";").first?
                .trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            if let encoded, let decoded = encoded.removingPercentEncoding, !decoded.isEmpty {
                return sanitizeFilename(decoded)
            }
        }
        if let range = disposition.range(of: "filename=", options: .caseInsensitive) {
            let raw = String(disposition[range.upperBound...])
                .components(separatedBy: ";").first?
                .trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            if let raw, !raw.isEmpty {
                return sanitizeFilename(raw)
            }
        }
        return nil
    }

    private func sanitizeFilename(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|")
        let cleaned = name.components(separatedBy: invalid).joined(separator: "_")
        return cleaned.isEmpty ? "node-config.yaml" : cleaned
    }
}

private struct AnyEncodable: Encodable {
    private let encodeBlock: (Encoder) throws -> Void

    init(_ wrapped: Encodable) {
        self.encodeBlock = wrapped.encode
    }

    func encode(to encoder: Encoder) throws {
        try encodeBlock(encoder)
    }
}
