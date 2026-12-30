import SwiftUI

struct AdminUsersView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var adminVM: AdminViewModel
    @ObservedObject var statsVM: StatsViewModel

    @State private var showCreateUserSheet = false
    @State private var createDeviceTargetUser: String?
    @State private var showCreateDeviceSheet = false
    @State private var resetPWUser: AdminUserItem?
    @State private var toggleUser: AdminUserItem?
    @State private var deleteUser: AdminUserItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if adminVM.isLoading && adminVM.users.isEmpty {
                        ProgressView("正在加载用户…")
                            .padding(.top, 48)
                    } else if let error = adminVM.errorMessage, adminVM.users.isEmpty {
                        ErrorStateCard(message: error) {
                            Task { await adminVM.refresh() }
                        }
                    } else if adminVM.users.isEmpty {
                        EmptyStateCard(icon: "person.2", message: "暂无用户")
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(adminVM.users) { user in
                                userCard(user)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .refreshable {
                await adminVM.refresh()
            }
            .navigationTitle("用户管理")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showCreateUserSheet = true
                        } label: {
                            Label("新建用户", systemImage: "person.badge.plus")
                        }
                        Button {
                            createDeviceTargetUser = adminVM.users.first?.username ?? appState.user?.username ?? ""
                            showCreateDeviceSheet = true
                        } label: {
                            Label("新建设备", systemImage: "plus.rectangle.on.rectangle")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("新建")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await adminVM.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(adminVM.isLoading)
                    .accessibilityLabel("刷新")
                }
            }
            .sheet(isPresented: $showCreateUserSheet) {
                CreateUserSheet { username, role in
                    try await adminVM.createUser(username: username, role: role)
                    appState.showToast("账号已创建，首次登录须修改密码", kind: .success)
                }
            }
            .sheet(isPresented: $showCreateDeviceSheet) {
                CreateDeviceSheet(
                    usernames: adminVM.users.map(\.username),
                    defaultUsername: createDeviceTargetUser ?? (adminVM.users.first?.username ?? "")
                ) { owner, name, withHome, chosenKind in
                    let createdID = try await adminVM.createDevice(username: owner, name: name, withHome: withHome)
                    if let chosenKind, let createdID, !createdID.isEmpty {
                        appState.setDeviceKind(chosenKind, for: createdID)
                    }
                    await statsVM.refresh()
                    appState.showToast("设备已创建", kind: .success)
                }
            }
            .confirmationDialog(
                "重置密码",
                isPresented: Binding(
                    get: { resetPWUser != nil },
                    set: { if !$0 { resetPWUser = nil } }
                ),
                titleVisibility: .visible,
                presenting: resetPWUser
            ) { user in
                Button("确认重置", role: .destructive) {
                    Task {
                        do {
                            try await adminVM.resetPassword(username: user.username)
                            appState.showToast("已重置 \(user.username) 的密码", kind: .success)
                        } catch {
                            appState.showToast(error.localizedDescription, kind: .error)
                        }
                    }
                }
                Button("取消", role: .cancel) {}
            } message: { user in
                Text("确定重置用户「\(user.username)」的密码吗？重置后现有会话立即失效，对方下次登录须强制修改密码。")
            }
            .confirmationDialog(
                (toggleUser?.enabled == true) ? "停用账号" : "启用账号",
                isPresented: Binding(
                    get: { toggleUser != nil },
                    set: { if !$0 { toggleUser = nil } }
                ),
                titleVisibility: .visible,
                presenting: toggleUser
            ) { user in
                let willEnable = !user.enabled
                Button(willEnable ? "确认启用" : "确认停用", role: willEnable ? nil : .destructive) {
                    Task {
                        do {
                            try await adminVM.setEnabled(username: user.username, enabled: willEnable)
                            appState.showToast(willEnable ? "已启用 \(user.username)" : "已停用 \(user.username)", kind: .success)
                        } catch {
                            appState.showToast(error.localizedDescription, kind: .error)
                        }
                    }
                }
                Button("取消", role: .cancel) {}
            } message: { user in
                if user.enabled {
                    Text("停用「\(user.username)」后其名下设备将一并失效且会话被注销，节点服务将短暂重启数秒。")
                } else {
                    Text("启用「\(user.username)」后恢复登录与未单独停用的设备访问，节点服务将短暂重启数秒。")
                }
            }
            .confirmationDialog(
                "删除账号",
                isPresented: Binding(
                    get: { deleteUser != nil },
                    set: { if !$0 { deleteUser = nil } }
                ),
                titleVisibility: .visible,
                presenting: deleteUser
            ) { user in
                Button("确认删除", role: .destructive) {
                    Task {
                        do {
                            try await adminVM.deleteUser(username: user.username)
                            await statsVM.refresh()
                            appState.showToast("已删除账号 \(user.username)", kind: .success)
                        } catch {
                            appState.showToast(error.localizedDescription, kind: .error)
                        }
                    }
                }
                Button("取消", role: .cancel) {}
            } message: { user in
                Text("确定永久删除用户「\(user.username)」吗？其名下设备与历史用量将一并删除，此操作不可恢复。")
            }
        }
    }

    private func userCard(_ user: AdminUserItem) -> some View {
        let isSelf = appState.user?.username == user.username

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(user.username)
                            .font(.headline)
                            .foregroundStyle(AppTheme.textPrimary)
                        if isSelf {
                            StatusBadge(text: "当前")
                        }
                    }

                    HStack(spacing: 6) {
                        StatusBadge(
                            text: user.roleDisplayName,
                            foreground: user.isAdmin ? AppTheme.accent : AppTheme.textSecondary,
                            background: user.isAdmin ? AppTheme.accentSoft : AppTheme.subtleBackground
                        )
                        StatusBadge(
                            text: user.enabled ? "正常" : "已停用",
                            foreground: user.enabled ? AppTheme.online : AppTheme.danger,
                            background: user.enabled ? AppTheme.onlineSoft : AppTheme.dangerSoft
                        )
                        if user.mustChangePassword {
                            StatusBadge(text: "待改密", foreground: AppTheme.warning, background: AppTheme.warningSoft)
                        }
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    Text(Formatting.gb(user.monthGB))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .monospacedDigit()
                    Text("日本主力 · \(user.deviceCount) 台设备")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .monospacedDigit()
                    if let night = user.monthGBNight, night > 0 {
                        Text("临时 \(Formatting.gb(night))")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.textMuted)
                            .monospacedDigit()
                    }
                }
            }

            Divider().overlay(AppTheme.border)

            HStack(spacing: 8) {
                Button {
                    createDeviceTargetUser = user.username
                    showCreateDeviceSheet = true
                } label: {
                    Label("新建设备", systemImage: "plus.circle")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(AppTheme.accentSoft)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    resetPWUser = user
                } label: {
                    Text("重置密码")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(AppTheme.subtleBackground)
                        )
                }
                .buttonStyle(.plain)

                Spacer()

                if !isSelf {
                    Menu {
                        Button(role: user.enabled ? .destructive : nil) {
                            toggleUser = user
                        } label: {
                            Label(user.enabled ? "停用账号" : "启用账号", systemImage: user.enabled ? "person.slash" : "person.crop.circle.badge.checkmark")
                        }
                        Button(role: .destructive) {
                            deleteUser = user
                        } label: {
                            Label("删除账号", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(AppTheme.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                    }
                }
            }
        }
        .telemetryCard(padding: 16)
        .opacity(user.enabled ? 1 : 0.65)
    }
}
