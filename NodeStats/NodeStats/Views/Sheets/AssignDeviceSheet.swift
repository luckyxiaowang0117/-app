import SwiftUI

struct AssignDeviceSheet: View {
    @Environment(\.dismiss) private var dismiss

    let device: DeviceItem
    let usernames: [String]
    let onSubmit: (String) async throws -> Void

    @State private var selectedUsername: String
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    init(device: DeviceItem, usernames: [String], onSubmit: @escaping (String) async throws -> Void) {
        self.device = device
        self.usernames = usernames
        self.onSubmit = onSubmit
        self._selectedUsername = State(initialValue: device.owner)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("设备")
                        Spacer()
                        Text(device.name)
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    Picker("归属用户", selection: $selectedUsername) {
                        ForEach(usernames, id: \.self) { user in
                            Text(user).tag(user)
                        }
                    }
                } footer: {
                    Text("节点凭证保持不变，该设备无需重新导入配置。")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(AppTheme.danger)
                    }
                }
            }
            .navigationTitle("调整设备归属")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .disabled(isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSubmitting ? "提交中…" : "确认调整") {
                        submit()
                    }
                    .disabled(isSubmitting || selectedUsername.isEmpty)
                }
            }
        }
    }

    private func submit() {
        guard !selectedUsername.isEmpty else {
            errorMessage = "请选择目标用户"
            return
        }
        if selectedUsername == device.owner {
            dismiss()
            return
        }
        isSubmitting = true
        errorMessage = nil
        Task {
            defer { isSubmitting = false }
            do {
                try await onSubmit(selectedUsername)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
