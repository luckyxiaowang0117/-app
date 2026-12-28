import SwiftUI

struct ChangePasswordView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = ChangePasswordViewModel()

    let isForced: Bool
    var onSuccess: (() -> Void)?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: isForced ? 48 : 20)

                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(AppTheme.accentSoft)
                                .frame(width: 44, height: 44)
                            Image(systemName: "lock.rotation")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                        }

                        Text(isForced ? "首次登录，请修改密码" : "修改密码")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(AppTheme.textPrimary)

                        Text(
                            isForced
                                ? "为保障节点安全，请先设置新密码（至少 8 位，且不能与初始密码相同）。"
                                : "新密码至少 8 位；修改成功后，其他设备上的会话将自动失效。"
                        )
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textSecondary)
                    }

                    VStack(spacing: 14) {
                        passwordField(title: "原密码", placeholder: "请输入当前密码", text: $vm.oldPassword)
                        passwordField(title: "新密码", placeholder: "至少 8 位", text: $vm.newPassword)
                        passwordField(title: "确认新密码", placeholder: "再次输入新密码", text: $vm.confirmPassword)
                    }

                    if let error = vm.errorMessage {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.caption)
                                .padding(.top, 2)
                            Text(error)
                                .font(.caption)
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

                    Button {
                        Task {
                            let ok = await vm.submit()
                            if ok {
                                if isForced {
                                    appState.handlePasswordChanged()
                                } else {
                                    appState.showToast("密码修改成功", kind: .success)
                                    onSuccess?()
                                    dismiss()
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if vm.isSubmitting {
                                ProgressView().tint(AppTheme.accentText)
                            }
                            Text(vm.isSubmitting ? "提交中…" : "保存新密码")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(vm.isSubmitting)

                    if isForced {
                        Button {
                            Task { await appState.logout() }
                        } label: {
                            Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(AppTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                }
                .telemetryCard(cornerRadius: 22, padding: 24)
                .frame(maxWidth: 420)

                Spacer(minLength: 32)
            }
            .padding(.horizontal, 20)
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationTitle(isForced ? "" : "修改密码")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func passwordField(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.textSecondary)
            SecureField(placeholder, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                        .fill(AppTheme.subtleBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                        .strokeBorder(AppTheme.borderStrong, lineWidth: 1)
                )
        }
    }
}
