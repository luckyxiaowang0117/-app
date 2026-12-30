import SwiftUI
import WidgetKit

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState

    @State private var showLogoutConfirm = false
    @State private var checkingHealth = false
    @State private var healthStatusText: String?
    @State private var healthIsOK: Bool?

    @State private var smallPoolServer: String = WidgetPreferencesStore.load().smallPoolServer
    @State private var mediumUsername: String = WidgetPreferencesStore.load().mediumUsername ?? ""
    @State private var availableWidgetUsers: [WidgetUserSummary] = WidgetDataStore.load()?.users ?? []

    var body: some View {
        NavigationStack {
            List {
                // 账号信息
                if let user = appState.user {
                    Section("当前账号") {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(AppTheme.accentSoft)
                                    .frame(width: 44, height: 44)
                                Text(String(user.username.prefix(1)).uppercased())
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(AppTheme.accent)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(user.username)
                                    .font(.headline)
                                    .foregroundStyle(AppTheme.textPrimary)
                                StatusBadge(
                                    text: user.roleDisplayName,
                                    foreground: user.isAdmin ? AppTheme.accent : AppTheme.textSecondary,
                                    background: user.isAdmin ? AppTheme.accentSoft : AppTheme.subtleBackground
                                )
                            }
                        }
                        .padding(.vertical, 4)

                        NavigationLink {
                            ChangePasswordView(isForced: false)
                        } label: {
                            Label("修改密码", systemImage: "key")
                        }
                    }
                }

                // 外观设置
                Section("外观") {
                    Picker("主题模式", selection: Binding(
                        get: { appState.appearanceMode },
                        set: { appState.setAppearance($0) }
                    )) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                // 数据同步（主 App 与小组件共用）
                Section {
                    Picker("自动刷新间隔", selection: Binding(
                        get: { appState.refreshInterval },
                        set: { newInterval in
                            appState.setRefreshInterval(newInterval)
                            appState.showToast("已设为每 \(newInterval.label) 自动刷新", kind: .success)
                        }
                    )) {
                        ForEach(WidgetRefreshInterval.allCases) { interval in
                            Text(interval.label).tag(interval)
                        }
                    }

                    Toggle("显示到期不续订节点", isOn: Binding(
                        get: { appState.showRetiringNodes },
                        set: { appState.setShowRetiringNodes($0) }
                    ))
                    .tint(AppTheme.accent)
                } header: {
                    Text("显示与同步")
                } footer: {
                    Text("主 App 前台与桌面小组件共用刷新间隔；关闭「显示到期不续订节点」后，概览页仅保留日本主力。")
                }

                // 桌面小组件配置
                Section {
                    Picker("小号显示流量池", selection: $smallPoolServer) {
                        Text("日本主力 666").tag("main")
                        Text("临时节点 666").tag("night")
                        Text("店内 Vultr").tag("vultr")
                    }
                    .onChange(of: smallPoolServer) { _, _ in
                        saveWidgetPreferences()
                    }

                    Picker("中号统计用户", selection: $mediumUsername) {
                        Text("跟随当前账号").tag("")
                        ForEach(availableWidgetUsers) { item in
                            Text(item.displayName).tag(item.username)
                        }
                    }
                    .onChange(of: mediumUsername) { _, _ in
                        saveWidgetPreferences()
                    }
                } header: {
                    Text("桌面小组件")
                } footer: {
                    Text("修改后将立即同步到桌面小组件；中号左侧固定显示日本主力，右侧显示所选用户的今日用量与最活跃 2 台设备。")
                }

                // 服务器信息
                Section("服务器") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("后端地址（只读）")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                        Text(AppConfig.baseURLString)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textPrimary)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)

                    Button {
                        checkHealth()
                    } label: {
                        HStack {
                            Label("连通性检查", systemImage: "network")
                                .foregroundStyle(AppTheme.textPrimary)
                            Spacer()
                            if checkingHealth {
                                ProgressView()
                                    .tint(AppTheme.accent)
                            } else if let text = healthStatusText {
                                Text(text)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(healthIsOK == true ? AppTheme.online : AppTheme.danger)
                            }
                        }
                    }
                    .disabled(checkingHealth)
                }

                // 关于
                Section("关于") {
                    HStack {
                        Text("App 版本")
                        Spacer()
                        Text(AppConfig.appVersion)
                            .foregroundStyle(AppTheme.textSecondary)
                            .monospacedDigit()
                    }
                    HStack {
                        Text("小组件共享组")
                        Spacer()
                        let available = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetConstants.appGroupID) != nil
                        Text(available ? "已连接" : "未连接")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(available ? AppTheme.online : AppTheme.danger)
                    }
                    Text(WidgetConstants.appGroupID)
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                        .textSelection(.enabled)
                }

                // 退出登录
                Section {
                    Button(role: .destructive) {
                        showLogoutConfirm = true
                    } label: {
                        HStack {
                            Spacer()
                            Text("退出登录")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("设置")
            .onAppear {
                let prefs = WidgetPreferencesStore.load()
                smallPoolServer = prefs.smallPoolServer
                mediumUsername = prefs.mediumUsername ?? ""
                availableWidgetUsers = WidgetDataStore.load()?.users ?? []
            }
            .confirmationDialog(
                "退出登录",
                isPresented: $showLogoutConfirm,
                titleVisibility: .visible
            ) {
                Button("退出登录", role: .destructive) {
                    Task { await appState.logout() }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("退出后将清除本机保存的登录会话 Cookie，下次使用需重新登录。")
            }
        }
    }

    private func saveWidgetPreferences() {
        var prefs = WidgetPreferencesStore.load()
        prefs.smallPoolServer = smallPoolServer
        prefs.mediumUsername = mediumUsername.isEmpty ? nil : mediumUsername
        prefs.appearanceMode = appState.appearanceMode.rawValue
        WidgetPreferencesStore.save(prefs)
        WidgetCenter.shared.reloadAllTimelines()
        appState.showToast("小组件设置已更新", kind: .success)
    }

    private func checkHealth() {
        checkingHealth = true
        healthStatusText = nil
        healthIsOK = nil
        Task {
            defer { checkingHealth = false }
            do {
                let res = try await APIClient.shared.checkHealth()
                healthIsOK = res.ok
                healthStatusText = res.ok ? "连接正常" : "响应异常"
            } catch {
                healthIsOK = false
                healthStatusText = "连接失败"
                appState.showToast(error.localizedDescription, kind: .error)
            }
        }
    }
}
