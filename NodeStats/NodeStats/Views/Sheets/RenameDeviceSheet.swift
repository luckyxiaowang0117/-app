import SwiftUI

struct RenameDeviceSheet: View {
    @Environment(\.dismiss) private var dismiss

    let device: DeviceItem
    let currentManualKind: DeviceKind?
    let onSubmit: (String, DeviceKind?) async throws -> Void

    @State private var name: String
    @State private var selectedKind: DeviceKind?
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    init(
        device: DeviceItem,
        currentManualKind: DeviceKind?,
        onSubmit: @escaping (String, DeviceKind?) async throws -> Void
    ) {
        self.device = device
        self.currentManualKind = currentManualKind
        self.onSubmit = onSubmit
        self._name = State(initialValue: device.name)
        self._selectedKind = State(initialValue: currentManualKind)
    }

    private var inferredKind: DeviceKind {
        DeviceKind.infer(from: name)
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

                Section {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(DeviceKind.selectableCases) { kind in
                            let isActive = (selectedKind == kind) || (selectedKind == nil && inferredKind == kind)
                            Button {
                                selectedKind = kind
                            } label: {
                                HStack(spacing: 8) {
                                    DeviceKindIconBadge(kind: kind, isOnline: true, size: 30)
                                    Text(kind.label)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(isActive ? AppTheme.accent : AppTheme.textPrimary)
                                    Spacer()
                                }
                                .padding(8)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(isActive ? AppTheme.accentSoft : AppTheme.subtleBackground)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(isActive ? AppTheme.accent : Color.clear, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)

                    if selectedKind != nil {
                        Button("恢复自动识别（当前：\(inferredKind.label)）") {
                            selectedKind = nil
                        }
                        .font(.caption)
                        .foregroundStyle(AppTheme.textSecondary)
                    }
                } header: {
                    Text("设备类型（可选）")
                } footer: {
                    Text("绑定设备 ID，保存后同步更新「流量概览 → 当前在线」图标。")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(AppTheme.danger)
                    }
                }
            }
            .navigationTitle("修改设备信息")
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
        if trimmed == device.name && selectedKind == currentManualKind {
            dismiss()
            return
        }
        isSubmitting = true
        errorMessage = nil
        Task {
            defer { isSubmitting = false }
            do {
                try await onSubmit(trimmed, selectedKind)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
