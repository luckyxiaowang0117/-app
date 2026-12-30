import SwiftUI

struct CreateDeviceSheet: View {
    @Environment(\.dismiss) private var dismiss

    let usernames: [String]
    let onSubmit: (String, String, Bool, DeviceKind?) async throws -> Void

    @State private var selectedUsername: String
    @State private var name = ""
    @State private var withHome = true
    @State private var manualKind: DeviceKind?
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    init(
        usernames: [String],
        defaultUsername: String,
        onSubmit: @escaping (String, String, Bool, DeviceKind?) async throws -> Void
    ) {
        self.usernames = usernames
        self.onSubmit = onSubmit
        let initial = usernames.contains(defaultUsername) ? defaultUsername : (usernames.first ?? defaultUsername)
        self._selectedUsername = State(initialValue: initial)
    }

    private var inferredKind: DeviceKind {
        DeviceKind.infer(from: name)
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

                    TextField("例如：iPhone 18 Pro", text: $name)
                        .autocorrectionDisabled()

                    Toggle("含家宽备胎节点", isOn: $withHome)
                        .tint(AppTheme.accent)
                } footer: {
                    Text("苹果 / Windows 建议开启家宽备胎；安卓 FlClash 如遇证书兼容问题可关闭。创建后节点服务将短暂重启数秒。")
                }

                Section {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(DeviceKind.selectableCases) { kind in
                            let isActive = (manualKind == kind) || (manualKind == nil && inferredKind == kind)
                            Button {
                                manualKind = kind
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
                } header: {
                    Text("设备类型（默认随名称自动识别）")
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
                try await onSubmit(owner, devName, withHome, manualKind)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
