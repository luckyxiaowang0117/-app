import SwiftUI

struct CreateDeviceSheet: View {
    @Environment(\.dismiss) private var dismiss

    let usernames: [String]
    let onSubmit: (String, String, Bool) async throws -> Void

    @State private var selectedUsername: String
    @State private var name = ""
    @State private var withHome = true
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    init(
        usernames: [String],
        defaultUsername: String,
        onSubmit: @escaping (String, String, Bool) async throws -> Void
    ) {
        self.usernames = usernames
        self.onSubmit = onSubmit
        let initial = usernames.contains(defaultUsername) ? defaultUsername : (usernames.first ?? defaultUsername)
        self._selectedUsername = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if !usernames.isEmpty {
                        Picker("归属用户", selection: $selectedUsername) {
                            ForEach(usernames, id: \.self) { u in
                                Text(u).tag(u)
                            }
                        }
                    } else {
                        TextField("归属用户名", text: $selectedUsername)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    TextField("例如：iPhone 16 Pro", text: $name)
                        .autocorrectionDisabled()

                    Toggle("含家宽备胎节点", isOn: $withHome)
                        .tint(AppTheme.accent)
                } footer: {
                    Text("苹果 / Windows 建议开启家宽备胎；安卓 FlClash 如遇证书兼容问题可关闭。创建后节点服务将短暂重启数秒。")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(AppTheme.danger)
                    }
                }
            }
            .navigationTitle("新建设备")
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
        let owner = selectedUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let devName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !owner.isEmpty else {
            errorMessage = "请选择归属用户"
            return
        }
        guard !devName.isEmpty, devName.count <= 40 else {
            errorMessage = "设备名不能为空且不超过 40 字"
            return
        }
        isSubmitting = true
        errorMessage = nil
        Task {
            defer { isSubmitting = false }
            do {
                try await onSubmit(owner, devName, withHome)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
