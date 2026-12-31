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
        case .invalidURL: return "请求地址无效"
        case .network(let m), .unauthorized(let m), .forbidden(let m, _), .locked(let m, _), .server(_, let m), .decoding(let m):
            return m
        }
    }
}

final class MacAPIClient {
    static let shared = MacAPIClient()

    private let session: URLSession
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    var onUnauthorized: (() -> Void)?
    var onMustChangePassword: (() -> Void)?

    private init() {
        let cookieStorage = HTTPCookieStorage.shared
        cookieStorage.cookieAcceptPolicy = .always
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = cookieStorage
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = MacAppConfig.requestTimeout
        config.timeoutIntervalForResource = MacAppConfig.requestTimeout * 2
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    func hasValidSessionCookie() -> Bool {
        guard let host = MacAppConfig.baseURL.host,
              let cookies = HTTPCookieStorage.shared.cookies else { return false }
        let now = Date()
        return cookies.contains { cookie in
            let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            let matches = host == domain || host.hasSuffix(".\(domain)") || domain.contains(host)
            let notExpired = cookie.expiresDate == nil || cookie.expiresDate! > now
            return matches && cookie.name == "session" && !cookie.value.isEmpty && notExpired
        }
    }

    func clearSessionCookies() {
        let storage = HTTPCookieStorage.shared
        let host = MacAppConfig.baseURL.host
        for cookie in storage.cookies ?? [] {
            if let host, cookie.domain.contains(host) || host.contains(cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))) {
                storage.deleteCookie(cookie)
            }
        }
    }

    func fullSubscriptionURL(path: String) -> String {
        if path.hasPrefix("https://") { return path }
        return MacAppConfig.baseURLString + (path.hasPrefix("/") ? path : "/\(path)")
    }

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
            path, method: method, queryItems: queryItems, body: body,
            timeout: timeout, skipAuthRedirect: skipAuthRedirect,
            skipForcePWRedirect: skipForcePWRedirect, mayRestart: mayRestart
        )
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding("数据解析失败：\(error.localizedDescription)")
        }
    }

    func requestRawData(_ path: String, queryItems: [URLQueryItem]? = nil) async throws -> (Data, HTTPURLResponse) {
        try await performRaw(path, method: "GET", queryItems: queryItems, body: nil, timeout: nil, skipAuthRedirect: false, skipForcePWRedirect: false, mayRestart: false)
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
        guard var components = URLComponents(url: MacAppConfig.baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.path = path
        if let queryItems, !queryItems.isEmpty { components.queryItems = queryItems }
        guard let url = components.url else { throw APIError.invalidURL }

        var req = URLRequest(url: url, timeoutInterval: timeout ?? MacAppConfig.requestTimeout)
        req.httpMethod = method
        req.assumesHTTP3Capable = false
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("NodeStats-macOS/\(MacAppConfig.appVersion)", forHTTPHeaderField: "User-Agent")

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
        } catch let err as URLError {
            if err.code == .cancelled { throw CancellationError() }
            if err.code == .timedOut {
                throw APIError.network(mayRestart ? "请求超时，节点可能正在重启。请稍后刷新确认结果。" : "请求超时，请检查网络后重试。")
            }
            if err.code == .notConnectedToInternet || err.code == .networkConnectionLost {
                throw APIError.network(mayRestart ? "请求中断，可能因节点正在短暂重启。请稍后刷新。" : "网络不可用，请检查网络连接。")
            }
            throw APIError.network("网络请求失败：\(err.localizedDescription)")
        } catch {
            if (error as NSError).code == NSURLErrorCancelled { throw CancellationError() }
            throw APIError.network("网络请求失败：\(error.localizedDescription)")
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.network("服务器返回了无效响应")
        }
        if (200...299).contains(http.statusCode) { return (data, http) }

        let payload = try? decoder.decode(APIErrorResponse.self, from: data)
        let msg = payload?.error?.trimmingCharacters(in: .whitespacesAndNewlines)
        let display = (msg?.isEmpty == false) ? msg! : "请求失败（HTTP \(http.statusCode)）"

        if http.statusCode == 401 {
            if !skipAuthRedirect { await MainActor.run { self.onUnauthorized?() } }
            throw APIError.unauthorized(display)
        }
        if http.statusCode == 423 {
            throw APIError.locked(display, lockedUntil: Formatting.parseISO(payload?.lockedUntil))
        }
        if http.statusCode == 403 {
            let mustChange = payload?.mustChangePassword == true || display.contains("修改密码") || display.contains("改密")
            if mustChange && !skipForcePWRedirect { await MainActor.run { self.onMustChangePassword?() } }
            throw APIError.forbidden(display, mustChangePassword: mustChange)
        }
        throw APIError.server(status: http.statusCode, message: display)
    }

    // MARK: - API Methods

    func checkHealth() async throws -> HealthResponse {
        try await request("/api/health", skipAuthRedirect: true, skipForcePWRedirect: true)
    }

    func fetchMe(timeout: TimeInterval = 8) async throws -> UserSession {
        try await request("/api/me", timeout: timeout, skipAuthRedirect: true, skipForcePWRedirect: true)
    }

    func login(username: String, password: String) async throws -> UserSession {
        struct P: Encodable { let username: String; let password: String }
        return try await request("/api/login", method: "POST", body: P(username: username, password: password), skipAuthRedirect: true, skipForcePWRedirect: true)
    }

    func logout() async {
        let _: OKResponse? = try? await request("/api/logout", method: "POST", skipAuthRedirect: true, skipForcePWRedirect: true)
        clearSessionCookies()
    }

    func changePassword(oldPassword: String, newPassword: String) async throws {
        struct P: Encodable { let old_password: String; let new_password: String }
        let _: OKResponse = try await request("/api/change-password", method: "POST", body: P(old_password: oldPassword, new_password: newPassword), skipForcePWRedirect: true)
    }

    func fetchMonths() async throws -> [String] {
        let res: MonthsResponse = try await request("/api/months")
        return res.months
    }

    func fetchStats(month: String?) async throws -> StatsResponse {
        let items = month.flatMap { $0.isEmpty ? nil : [URLQueryItem(name: "month", value: $0)] }
        return try await request("/api/stats", queryItems: items)
    }

    func fetchSubscription(deviceID: String) async throws -> String {
        let res: SubscriptionResponse = try await request("/api/device/subscription", queryItems: [URLQueryItem(name: "device_id", value: deviceID)])
        guard let path = res.path, !path.isEmpty else { throw APIError.server(status: 500, message: "未获取到订阅链接") }
        return fullSubscriptionURL(path: path)
    }

    func resetSubscription(deviceID: String) async throws -> String {
        struct P: Encodable { let device_id: String }
        let res: SubscriptionResponse = try await request("/api/device/subscription/reset", method: "POST", body: P(device_id: deviceID), mayRestart: true)
        if let path = res.path, !path.isEmpty { return fullSubscriptionURL(path: path) }
        return try await fetchSubscription(deviceID: deviceID)
    }

    func renameDevice(deviceID: String, name: String) async throws {
        struct P: Encodable { let device_id: String; let name: String }
        let _: OKResponse = try await request("/api/device/rename", method: "POST", body: P(device_id: deviceID, name: name))
    }

    func fetchAdminUsers() async throws -> [AdminUserItem] { try await request("/api/admin/users") }

    func createUser(username: String, role: String) async throws {
        struct P: Encodable { let username: String; let role: String }
        let _: OKResponse = try await request("/api/admin/users", method: "POST", body: P(username: username, role: role))
    }

    func resetUserPassword(username: String) async throws {
        struct P: Encodable { let username: String }
        let _: OKResponse = try await request("/api/admin/users/reset-password", method: "POST", body: P(username: username))
    }

    func setUserEnabled(username: String, enabled: Bool) async throws {
        struct P: Encodable { let username: String; let enabled: Bool }
        let _: OKResponse = try await request("/api/admin/users/set-enabled", method: "POST", body: P(username: username, enabled: enabled), mayRestart: true)
    }

    func deleteUser(username: String) async throws {
        struct P: Encodable { let username: String }
        let _: OKResponse = try await request("/api/admin/users/delete", method: "POST", body: P(username: username), mayRestart: true)
    }

    @discardableResult
    func createDevice(username: String, name: String, withHome: Bool) async throws -> String? {
        struct P: Encodable { let username: String; let name: String; let with_home: Bool }
        let res: CreateDeviceResponse = try await request("/api/admin/device/create", method: "POST", body: P(username: username, name: name, with_home: withHome), mayRestart: true)
        return res.deviceID
    }

    func assignDevice(deviceID: String, username: String) async throws {
        struct P: Encodable { let device_id: String; let username: String }
        let _: OKResponse = try await request("/api/admin/device/assign", method: "POST", body: P(device_id: deviceID, username: username))
    }

    func setDeviceEnabled(deviceID: String, enabled: Bool) async throws {
        struct P: Encodable { let device_id: String; let enabled: Bool }
        let _: OKResponse = try await request("/api/admin/device/set-enabled", method: "POST", body: P(device_id: deviceID, enabled: enabled), mayRestart: true)
    }

    func deleteDevice(deviceID: String) async throws {
        struct P: Encodable { let device_id: String }
        let _: OKResponse = try await request("/api/admin/device/delete", method: "POST", body: P(device_id: deviceID), mayRestart: true)
    }

    func setPoolUsed(server: String, month: String, usedGB: Double) async throws {
        struct P: Encodable { let server: String; let month: String; let used_gb: Double }
        let _: OKResponse = try await request("/api/admin/pool/set-used", method: "POST", body: P(server: server, month: month, used_gb: usedGB))
    }

    func fetchDeviceConfigYAML(deviceID: String, fallbackName: String) async throws -> (Data, String) {
        let (data, http) = try await requestRawData("/api/admin/device/config", queryItems: [URLQueryItem(name: "device_id", value: deviceID)])
        let filename = extractFilename(from: http.value(forHTTPHeaderField: "Content-Disposition")) ?? "VPS-\(fallbackName).yaml"
        return (data, filename)
    }

    private func extractFilename(from disposition: String?) -> String? {
        guard let disposition else { return nil }
        if let r = disposition.range(of: "filename*=UTF-8''", options: .caseInsensitive) {
            let enc = String(disposition[r.upperBound...]).components(separatedBy: ";").first?.trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            if let enc, let dec = enc.removingPercentEncoding, !dec.isEmpty { return dec }
        }
        return nil
    }
}

private struct AnyEncodable: Encodable {
    private let block: (Encoder) throws -> Void
    init(_ w: Encodable) { block = w.encode }
    func encode(to encoder: Encoder) throws { try block(encoder) }
}
