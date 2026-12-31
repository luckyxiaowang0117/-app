import AppKit
import ServiceManagement
import SwiftUI

enum MacRootRoute: Equatable {
    case booting
    case bootError(String)
    case login
    case forceChangePassword
    case main
}

enum MacSidebarItem: Hashable {
    case traffic
    case devices
    case users
    case settings
}

struct MacToast: Equatable, Identifiable {
    enum Kind { case success, error }
    let id = UUID()
    let text: String
    let kind: Kind
}

@MainActor
final class MacAppState: ObservableObject {
    @Published var route: MacRootRoute = .booting
    @Published var user: UserSession?
    @Published var selectedPage: MacSidebarItem = .traffic
    @Published var toast: MacToast?

    @Published var appearanceMode: MacAppearanceMode
    @Published var menuBarStyle: MenuBarDisplayStyle
    @Published var launchAtLogin: Bool = false
    @Published var showRetiringNodes: Bool = true
    @Published var deviceTypeOverrides: [String: String] = [:]

    let statsVM = MacStatsViewModel()
    let adminVM = MacAdminViewModel()

    private var toastTask: Task<Void, Never>?
    private var autoRefreshTask: Task<Void, Never>?

    init() {
        let savedAppearance = UserDefaults.standard.string(forKey: MacAppConfig.appearanceModeKey)
        self.appearanceMode = MacAppearanceMode(rawValue: savedAppearance ?? "") ?? .dark

        let savedStyle = UserDefaults.standard.string(forKey: MacAppConfig.menuBarStyleKey)
        self.menuBarStyle = MenuBarDisplayStyle(rawValue: savedStyle ?? "") ?? .iconAndRemainingPercent

        if UserDefaults.standard.object(forKey: MacAppConfig.showRetiringNodesKey) != nil {
            self.showRetiringNodes = UserDefaults.standard.bool(forKey: MacAppConfig.showRetiringNodesKey)
        } else {
            self.showRetiringNodes = true
        }

        if let dict = UserDefaults.standard.dictionary(forKey: MacAppConfig.deviceTypeOverridesKey) as? [String: String] {
            self.deviceTypeOverrides = dict
        }

        self.launchAtLogin = SMAppService.mainApp.status == .enabled

        applySystemAppearance()

        MacAPIClient.shared.onUnauthorized = { [weak self] in
            self?.handleUnauthorized()
        }
        MacAPIClient.shared.onMustChangePassword = { [weak self] in
            self?.handleMustChangePassword()
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    func applySystemAppearance() {
        switch appearanceMode {
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .system:
            // 显式置 nil，确保释放 AppKit 覆盖，真实跟随 macOS 系统深浅色
            NSApp.appearance = nil
        }
    }

    func setAppearance(_ mode: MacAppearanceMode) {
        appearanceMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: MacAppConfig.appearanceModeKey)
        applySystemAppearance()
    }

    func setMenuBarStyle(_ style: MenuBarDisplayStyle) {
        menuBarStyle = style
        UserDefaults.standard.set(style.rawValue, forKey: MacAppConfig.menuBarStyleKey)
    }

    func setShowRetiringNodes(_ show: Bool) {
        showRetiringNodes = show
        UserDefaults.standard.set(show, forKey: MacAppConfig.showRetiringNodesKey)
    }

    func effectiveDeviceKind(for device: DeviceItem) -> MacDeviceKind {
        if let raw = deviceTypeOverrides[device.deviceID],
           let kind = MacDeviceKind(rawValue: raw) {
            return kind
        }
        return MacDeviceKind.infer(from: device.name)
    }

    func manualDeviceKind(for deviceID: String) -> MacDeviceKind? {
        guard let raw = deviceTypeOverrides[deviceID] else { return nil }
        return MacDeviceKind(rawValue: raw)
    }

    func setDeviceKind(_ kind: MacDeviceKind?, for deviceID: String) {
        if let kind {
            deviceTypeOverrides[deviceID] = kind.rawValue
        } else {
            deviceTypeOverrides.removeValue(forKey: deviceID)
        }
        UserDefaults.standard.set(deviceTypeOverrides, forKey: MacAppConfig.deviceTypeOverridesKey)
    }

    func pruneDeviceOverrides(validIDs: Set<String>) {
        guard !validIDs.isEmpty else { return }
        let filtered = deviceTypeOverrides.filter { validIDs.contains($0.key) }
        if filtered.count != deviceTypeOverrides.count {
            deviceTypeOverrides = filtered
            UserDefaults.standard.set(filtered, forKey: MacAppConfig.deviceTypeOverridesKey)
        }
    }

    func refreshLaunchAtLoginStatus() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func openSystemLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = SMAppService.mainApp.status == .enabled
            showToast(launchAtLogin ? "已开启开机自动启动" : "已关闭开机自动启动", kind: .success)
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            let nsError = error as NSError
            let isPermDenied = nsError.code == 1
                || nsError.domain == "SMAppServiceErrorDomain"
                || error.localizedDescription.contains("Operation not permitted")
            if isPermDenied {
                showToast("临时签名版请在「系统设置 → 登录项」中手动添加本应用", kind: .error)
                SMAppService.openSystemSettingsLoginItems()
            } else {
                showToast("设置开机启动失败：\(error.localizedDescription)", kind: .error)
            }
        }
    }

    func bootstrap() async {
        guard MacAPIClient.shared.hasValidSessionCookie() else {
            user = nil
            route = .login
            return
        }

        route = .booting
        do {
            let me = try await MacAPIClient.shared.fetchMe(timeout: 8)
            user = me
            if me.mustChangePassword {
                route = .forceChangePassword
            } else {
                route = .main
                await loadWorkspaceData()
                startAutoRefresh()
            }
        } catch APIError.unauthorized {
            MacAPIClient.shared.clearSessionCookies()
            user = nil
            route = .login
        } catch APIError.forbidden(_, let mustChange) where mustChange {
            user = UserSession(username: user?.username ?? "", role: user?.role ?? "user", mustChangePassword: true)
            route = .forceChangePassword
        } catch {
            route = .bootError(error.localizedDescription)
        }
    }

    func loadWorkspaceData() async {
        await statsVM.loadInitial()
        if user?.isAdmin == true {
            await adminVM.refresh()
        }
    }

    func handleLoginSuccess(_ session: UserSession) {
        user = session
        selectedPage = .traffic
        if session.mustChangePassword {
            route = .forceChangePassword
        } else {
            route = .main
            Task { await loadWorkspaceData() }
            startAutoRefresh()
        }
    }

    func handlePasswordChanged() {
        if var cur = user {
            cur.mustChangePassword = false
            user = cur
        }
        selectedPage = .traffic
        route = .main
        showToast("密码修改成功", kind: .success)
        Task { await loadWorkspaceData() }
        startAutoRefresh()
    }

    func logout() async {
        stopAutoRefresh()
        await MacAPIClient.shared.logout()
        user = nil
        statsVM.reset()
        adminVM.reset()
        selectedPage = .traffic
        route = .login
    }

    private func handleUnauthorized() {
        guard route != .login else { return }
        stopAutoRefresh()
        MacAPIClient.shared.clearSessionCookies()
        user = nil
        statsVM.reset()
        adminVM.reset()
        route = .login
        showToast("登录已过期，请重新登录", kind: .error)
    }

    private func handleMustChangePassword() {
        if var cur = user {
            cur.mustChangePassword = true
            user = cur
        }
        route = .forceChangePassword
    }

    func startAutoRefresh() {
        stopAutoRefresh()
        autoRefreshTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(MacAppConfig.autoRefreshIntervalSeconds * 1_000_000_000))
                guard !Task.isCancelled, self.route == .main else { break }
                await self.statsVM.refresh(silent: true)
            }
        }
    }

    func stopAutoRefresh() {
        autoRefreshTask?.cancel()
        autoRefreshTask = nil
    }

    func showToast(_ text: String, kind: MacToast.Kind = .success) {
        toastTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) {
            toast = MacToast(text: text, kind: kind)
        }
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                self?.toast = nil
            }
        }
    }

    func bringMainWindowToFront(openWindow: OpenWindowAction) {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "main")
    }
}
