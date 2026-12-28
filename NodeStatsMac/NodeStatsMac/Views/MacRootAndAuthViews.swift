import SwiftUI

struct MacRootView: View {
    @EnvironmentObject private var appState: MacAppState

    var body: some View {
        ZStack(alignment: .bottom) {
            MacTheme.background.ignoresSafeArea()

            switch appState.route {
            case .booting:
                VStack(spacing: 12) {
                    ProgressView().tint(MacTheme.accent)
                    Text("正在验证登录状态…").font(.subheadline).foregroundStyle(MacTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task { await appState.bootstrap() }

            case .bootError(let msg):
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.largeTitle).foregroundStyle(MacTheme.danger)
                    Text(msg).foregroundStyle(MacTheme.textSecondary)
                    HStack(spacing: 10) {
                        Button("重试") { Task { await appState.bootstrap() } }.buttonStyle(.borderedProminent)
                        Button("前往登录") { appState.route = .login }.buttonStyle(.bordered)
                    }
                }
                .padding(32)

            case .login:
                MacLoginView()

            case .forceChangePassword:
                MacChangePasswordView(isForced: true)

            case .main:
                MacMainWindowView()
            }

            if let toast = appState.toast {
                HStack(spacing: 8) {
                    Image(systemName: toast.kind == .success ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(toast.kind == .success ? MacTheme.online : MacTheme.danger)
                    Text(toast.text).font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MacTheme.cardBackground))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(MacTheme.border, lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
                .padding(.bottom, 22)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

struct MacLoginView: View {
    @EnvironmentObject private var appState: MacAppState

    @State private var username: String = UserDefaults.standard.string(forKey: MacAppConfig.rememberUsernameKey) ?? ""
    @State private var password: String = ""
    @State private var remember = true
    @State private var submitting = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MacTheme.accentSoft).frame(width: 48, height: 48)
                Image(systemName: "waveform.path.ecg").font(.title2.weight(.semibold)).foregroundStyle(MacTheme.accent)
            }
            Text("节点流量统计").font(.title2.weight(.bold)).foregroundStyle(MacTheme.textPrimary)
            Text("使用管理员分配的账号登录").font(.subheadline).foregroundStyle(MacTheme.textSecondary)

            VStack(spacing: 12) {
                TextField("用户名", text: $username)
                    .textFieldStyle(.roundedBorder)
                SecureField("密码", text: $password)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { login() }
                Toggle("记住用户名", isOn: $remember)
                    .toggleStyle(.checkbox)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: 300)

            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(MacTheme.danger).frame(width: 300, alignment: .leading)
            }

            Button(submitting ? "登录中…" : "登录") { login() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(submitting)
                .frame(width: 300)

            Text("仅通过 HTTPS 连接 · 会话保持 30 天").font(.caption2).foregroundStyle(MacTheme.textMuted)
        }
        .padding(32)
        .macCard(padding: 32, radius: 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func login() {
        let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty, !password.isEmpty else {
            errorMessage = "请输入用户名和密码"
            return
        }
        submitting = true
        errorMessage = nil
        Task {
            defer { submitting = false }
            do {
                let session = try await MacAPIClient.shared.login(username: u, password: password)
                if remember { UserDefaults.standard.set(u, forKey: MacAppConfig.rememberUsernameKey) }
                else { UserDefaults.standard.removeObject(forKey: MacAppConfig.rememberUsernameKey) }
                password = ""
                appState.handleLoginSuccess(session)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

struct MacChangePasswordView: View {
    @EnvironmentObject private var appState: MacAppState
    @Environment(\.dismiss) private var dismiss

    let isForced: Bool
    @State private var oldPW = ""
    @State private var newPW = ""
    @State private var confirmPW = ""
    @State private var submitting = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 16) {
            Text(isForced ? "首次登录，请修改密码" : "修改密码").font(.title3.weight(.bold))
            Text("新密码至少 8 位，且不能与初始密码相同").font(.caption).foregroundStyle(MacTheme.textSecondary)

            VStack(spacing: 10) {
                SecureField("原密码", text: $oldPW).textFieldStyle(.roundedBorder)
                SecureField("新密码（至少 8 位）", text: $newPW).textFieldStyle(.roundedBorder)
                SecureField("确认新密码", text: $confirmPW).textFieldStyle(.roundedBorder)
            }
            .frame(width: 280)

            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(MacTheme.danger)
            }

            HStack(spacing: 10) {
                if isForced {
                    Button("退出登录") { Task { await appState.logout() } }.buttonStyle(.bordered)
                } else {
                    Button("取消") { dismiss() }.buttonStyle(.bordered)
                }
                Button(submitting ? "提交中…" : "保存新密码") { submit() }
                    .buttonStyle(.borderedProminent)
                    .disabled(submitting)
            }
        }
        .padding(28)
        .macCard(padding: 28, radius: 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func submit() {
        guard !oldPW.isEmpty, newPW.count >= 8, newPW == confirmPW, newPW != oldPW else {
            errorMessage = "请检查密码长度（≥8 位）及两次输入是否一致"
            return
        }
        submitting = true
        errorMessage = nil
        Task {
            defer { submitting = false }
            do {
                try await MacAPIClient.shared.changePassword(oldPassword: oldPW, newPassword: newPW)
                if isForced { appState.handlePasswordChanged() }
                else { appState.showToast("密码修改成功"); dismiss() }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
