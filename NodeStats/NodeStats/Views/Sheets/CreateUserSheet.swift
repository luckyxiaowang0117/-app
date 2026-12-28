import SwiftUI

struct CreateUserSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onSubmit: (String, String) async throws -> Void

    @State private var username = ""
    @State private var role = "user"
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("例如：zhangsan", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("角色", selection: $role) {
                        Text("普通用户").tag("user")
                        Text("管理员").tag("admin")
                    }
                } footer: {
                    Text("新用户将使用后端设定的初始密码，首次登录会被强制要求修改密码。")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(AppTheme.danger)
                    }
                }
            }
            .navigationTitle("新建账号")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .disabled(isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSubmitting ? "创建中…" : "创建") {
                        submit()
                    }
                    .disabled(isSubmitting)
                }
            }
        }
    }

    private func submit() {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "请输入用户名"
            return
        }
        isSubmitting = true
        errorMessage = nil
        Task {
            defer { isSubmitting = false }
            do {
                try await onSubmit(trimmed, role)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
