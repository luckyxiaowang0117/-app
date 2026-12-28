import SwiftUI

struct SetPoolUsedSheet: View {
    @Environment(\.dismiss) private var dismiss

    let pool: PoolInfo
    let month: String
    let onSubmit: (Double) async throws -> Void

    @State private var inputText: String
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    init(pool: PoolInfo, month: String, onSubmit: @escaping (Double) async throws -> Void) {
        self.pool = pool
        self.month = month
        self.onSubmit = onSubmit
        self._inputText = State(initialValue: String(format: "%.2f", pool.usedGB))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("目标流量池")
                        Spacer()
                        Text(pool.label)
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    HStack {
                        Text("统计月份")
                        Spacer()
                        Text(month)
                            .foregroundStyle(AppTheme.textSecondary)
                            .monospacedDigit()
                    }
                }

                Section {
                    TextField("例如：120.50", text: $inputText)
                        .keyboardType(.decimalPad)
                } header: {
                    Text("实际已用流量（GB）")
                } footer: {
                    Text("按该服务器后台用量填写，只校准这一台，不影响另外两个流量池。之后新增采集量继续累加；设备明细不变。")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(AppTheme.danger)
                    }
                }
            }
            .navigationTitle("修正实际用量")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .disabled(isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSubmitting ? "保存中…" : "保存校准") {
                        submit()
                    }
                    .disabled(isSubmitting)
                }
            }
        }
    }

    private func submit() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(trimmed), value.isFinite, value >= 0, value <= 100_000 else {
            errorMessage = "请输入 0 到 100,000 之间的数字（GB）"
            return
        }
        isSubmitting = true
        errorMessage = nil
        Task {
            defer { isSubmitting = false }
            do {
                try await onSubmit(value)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
