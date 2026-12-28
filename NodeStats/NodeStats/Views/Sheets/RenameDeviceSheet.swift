import SwiftUI

struct RenameDeviceSheet: View {
    @Environment(\.dismiss) private var dismiss

    let device: DeviceItem
    let onSubmit: (String) async throws -> Void

    @State private var name: String
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    init(device: DeviceItem, onSubmit: @escaping (String) async throws -> Void) {
        self.device = device
        self.onSubmit = onSubmit
        self._name = State(initialValue: device.name)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("请输入新的设备名称", text: $name)
                        .autocorrectionDisabled()
                } header: {
                    Text("设备显示名（最多 40 字）")
                } footer: {
                    Text("仅修改显示名称，不影响节点连接与现有配置。")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(AppTheme.danger)
                    }
                }
            }
            .navigationTitle("修改设备名称")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .disabled(isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSubmitting ? "保存中…" : "保存") {
                        submit()
                    }
                    .disabled(isSubmitting)
                }
            }
        }
    }

    private func submit() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 40 else {
            errorMessage = "设备名不能为空且不超过 40 字"
            return
        }
        if trimmed == device.name {
            dismiss()
            return
        }
        isSubmitting = true
        errorMessage = nil
        Task {
            defer { isSubmitting = false }
            do {
                try await onSubmit(trimmed)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
