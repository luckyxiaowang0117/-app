import SwiftUI
import WidgetKit

enum RootRoute: Equatable {
    case booting
    case bootError(String)
    case login
    case forceChangePassword
    case main
}

struct ToastMessage: Equatable, Identifiable {
    enum Kind {
        case success
        case error
        case info
    }

    let id = UUID()
    let text: String
    let kind: Kind
}

@MainActor
final class AppState: ObservableObject {
    @Published var route: RootRoute = .booting
    @Published var user: UserSession?
    @Published var selectedTab: MainTab = .traffic
    @Published var toast: ToastMessage?
    @Published var appearanceMode: AppearanceMode
    @Published var refreshInterval: WidgetRefreshInterval
    @Published var showRetiringNodes: Bool
    @Published var deviceTypeOverrides: [String: String]

    private var toastTask: Task<Void, Never>?

    init() {
        let saved = UserDefaults.standard.string(forKey: AppConfig.appearanceModeKey)
        let mode = AppearanceMode(rawValue: saved ?? "") ?? .dark
        self.appearanceMode = mode

        var prefs = WidgetPreferencesStore.load()
        self.refreshInterval = WidgetRefreshInterval.sanitized(prefs.refreshIntervalMinutes)
        self.showRetiringNodes = prefs.showRetiringNodes
        self.deviceTypeOverrides = prefs.deviceTypeOverrides
        if prefs.appearanceMode != mode.rawValue {
            prefs.appearanceMode = mode.rawValue
            WidgetPreferencesStore.save(prefs)
        }

        APIClient.shared.onUnauthorized = { [weak self] in
            guard let self else { return }
            self.handleUnauthorized()
        }
        APIClient.shared.onMustChangePassword = { [weak self] in
            guard let self else { return }
            self.handleMustChangePassword()
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    func setAppearance(_ mode: AppearanceMode) {
        appearanceMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: AppConfig.appearanceModeKey)
        var prefs = WidgetPreferencesStore.load()
        prefs.appearanceMode = mode.rawValue
        WidgetPreferencesStore.save(prefs)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func setRefreshInterval(_ interval: WidgetRefreshInterval) {
        refreshInterval = interval
        var prefs = WidgetPreferencesStore.load()
        prefs.refreshIntervalMinutes = interval.rawValue
        WidgetPreferencesStore.save(prefs)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func setShowRetiringNodes(_ show: Bool) {
        showRetiringNodes = show
        var prefs = WidgetPreferencesStore.load()
        prefs.showRetiringNodes = show
        WidgetPreferencesStore.save(prefs)
    }

    func effectiveDeviceKind(for device: DeviceItem) -> DeviceKind {
        if let raw = deviceTypeOverrides[device.deviceID],
           let kind = DeviceKind(rawValue: raw) {
            return kind
        }
        return DeviceKind.infer(from: device.name)
    }

    func manualDeviceKind(for deviceID: String) -> DeviceKind? {
        guard let raw = deviceTypeOverrides[deviceID] else { return nil }
        return DeviceKind(rawValue: raw)
    }

    func setDeviceKind(_ kind: DeviceKind?, for deviceID: String) {
        if let kind {
            deviceTypeOverrides[deviceID] = kind.rawValue
        } else {
            deviceTypeOverrides.removeValue(forKey: deviceID)
        }
        var prefs = WidgetPreferencesStore.load()
        prefs.deviceTypeOverrides = deviceTypeOverrides
        WidgetPreferencesStore.save(prefs)
    }

    func pruneDeviceOverrides(validIDs: Set<String>) {
        guard !validIDs.isEmpty else { return }
        let filtered = deviceTypeOverrides.filter { validIDs.contains($0.key) }
        if filtered.count != deviceTypeOverrides.count {
            deviceTypeOverrides = filtered
            var prefs = WidgetPreferencesStore.load()
            prefs.deviceTypeOverrides = filtered
            WidgetPreferencesStore.save(prefs)
        }
    }

    func bootstrap() async {
        // 本机无有效 session Cookie 时直接进入登录页，避免启动空白等待网络请求
        guard APIClient.shared.hasValidSessionCookie() else {
            user = nil
            route = .login
            return
        }

        route = .booting
        do {
            let me = try await APIClient.shared.fetchMe(timeout: 8)
            user = me
            if me.mustChangePassword {
                route = .forceChangePassword
            } else {
                route = .main
            }
        } catch APIError.unauthorized {
            APIClient.shared.clearSessionCookies()
            user = nil
            route = .login
        } catch APIError.forbidden(_, let mustChange) where mustChange {
            user = UserSession(username: user?.username ?? "", role: user?.role ?? "user", mustChangePassword: true)
            route = .forceChangePassword
        } catch {
            route = .bootError(error.localizedDescription)
        }
    }

    func handleLoginSuccess(_ session: UserSession) {
        user = session
        selectedTab = .traffic
        if session.mustChangePassword {
            route = .forceChangePassword
        } else {
            route = .main
        }
    }

    func handlePasswordChanged() {
        if var current = user {
            current.mustChangePassword = false
            user = current
        }
        selectedTab = .traffic
        route = .main
        showToast("密码修改成功", kind: .success)
    }

    func logout() async {
        await APIClient.shared.logout()
        WidgetDataStore.clear()
        WidgetCenter.shared.reloadAllTimelines()
        user = nil
        selectedTab = .traffic
        route = .login
    }

    private func handleUnauthorized() {
        guard route != .login else { return }
        APIClient.shared.clearSessionCookies()
        WidgetDataStore.clear()
        WidgetCenter.shared.reloadAllTimelines()
        user = nil
        selectedTab = .traffic
        route = .login
        showToast("登录已过期，请重新登录", kind: .error)
    }

    private func handleMustChangePassword() {
        if var current = user {
            current.mustChangePassword = true
            user = current
        }
        route = .forceChangePassword
    }

    func showToast(_ text: String, kind: ToastMessage.Kind = .success) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
            toast = ToastMessage(text: text, kind: kind)
        }
        let duration: UInt64 = text.count > 22 ? 3_800_000_000 : 2_600_000_000
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: duration)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                self?.toast = nil
            }
        }
    }
}

enum MainTab: Hashable {
    case traffic
    case devices
    case admin
    case settings
}
