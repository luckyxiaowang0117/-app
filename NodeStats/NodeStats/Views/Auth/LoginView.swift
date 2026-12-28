import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var vm = LoginViewModel()
    @State private var showPassword = false
    @FocusState private var focusedField: Field?

    private enum Field {
        case username, password
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: 48)

                VStack(alignment: .leading, spacing: 20) {
                    // 品牌标识
                    VStack(alignment: .leading, spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(AppTheme.accentSoft)
                                .frame(width: 44, height: 44)
                            Image(systemName: "waveform.path.ecg")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                        }

                        Text("节点流量统计")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(AppTheme.textPrimary)

                        Text("请使用管理员分配的账号登录查看用量")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textSecondary)
                    }

                    // 表单
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("用户名")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(AppTheme.textSecondary)
                            TextField("请输入用户名", text: $vm.username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .textContentType(.username)
                                .submitLabel(.next)
                                .focused($focusedField, equals: .username)
                                .onSubmit { focusedField = .password }
                                .padding(.horizontal, 14)
                                .frame(minHeight: 46)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                                        .fill(AppTheme.subtleBackground)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                                        .strokeBorder(focusedField == .username ? AppTheme.accent : AppTheme.borderStrong, lineWidth: 1)
                                )
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("密码")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(AppTheme.textSecondary)
                            HStack(spacing: 8) {
                                Group {
                                    if showPassword {
                                        TextField("请输入密码", text: $vm.password)
                                    } else {
                                        SecureField("请输入密码", text: $vm.password)
                                    }
                                }
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .textContentType(.password)
                                .submitLabel(.go)
                                .focused($focusedField, equals: .password)
                                .onSubmit { triggerLogin() }

                                Button {
                                    showPassword.toggle()
                                } label: {
                                    Image(systemName: showPassword ? "eye.slash" : "eye")
                                        .foregroundStyle(AppTheme.textMuted)
                                        .frame(width: 30, height: 30)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(showPassword ? "隐藏密码" : "显示密码")
                            }
                            .padding(.leading, 14)
                            .padding(.trailing, 8)
                            .frame(minHeight: 46)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                                    .fill(AppTheme.subtleBackground)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                                    .strokeBorder(focusedField == .password ? AppTheme.accent : AppTheme.borderStrong, lineWidth: 1)
                            )
                        }

                        Toggle(isOn: $vm.rememberUsername) {
                            Text("记住用户名")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                        .tint(AppTheme.accent)
                        .padding(.top, 2)
                    }

                    // 错误或锁定提示
                    if vm.isLocked {
                        errorBanner(vm.lockDisplayMessage, icon: "lock.fill")
                    } else if let error = vm.errorMessage {
                        errorBanner(error, icon: "exclamationmark.circle.fill")
                    }

                    // 登录按钮
                    Button(action: triggerLogin) {
                        HStack(spacing: 8) {
                            if vm.isSubmitting {
                                ProgressView()
                                    .tint(AppTheme.accentText)
                            }
                            Text(vm.isLocked ? "账号已锁定" : (vm.isSubmitting ? "登录中…" : "登录"))
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(vm.isSubmitting || vm.isLocked)
                    .opacity((vm.isSubmitting || vm.isLocked) ? 0.6 : 1)

                    Text("登录状态将保持 30 天 · 仅通过 HTTPS 连接")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .telemetryCard(cornerRadius: 22, padding: 24)
                .frame(maxWidth: 420)

                Spacer(minLength: 48)
            }
            .padding(.horizontal, 20)
        }
        .background(AppTheme.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .onDisappear { vm.stopTimer() }
    }

    private func errorBanner(_ text: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .padding(.top, 2)
            Text(text)
                .font(.caption)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(AppTheme.danger)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                .fill(AppTheme.dangerSoft)
        )
    }

    private func triggerLogin() {
        focusedField = nil
        Task {
            if let session = await vm.submit() {
                appState.handleLoginSuccess(session)
            }
        }
    }
}
