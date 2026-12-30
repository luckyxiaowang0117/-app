import SwiftUI

extension DeviceKind {
    var tintColor: Color {
        switch self {
        case .iphone: return Color(hex: 0x38BDF8)
        case .android: return Color(hex: 0x22C55E)
        case .mac: return Color(hex: 0xA78BFA)
        case .windows: return Color(hex: 0x60A5FA)
        case .other: return Color(hex: 0x94A3B8)
        }
    }

    var softBackground: Color {
        tintColor.opacity(0.15)
    }
}

struct DeviceKindIconBadge: View {
    let kind: DeviceKind
    let isOnline: Bool
    var size: CGFloat = 38

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                .fill(kind.softBackground)
                .frame(width: size, height: size)
                .overlay(
                    Image(systemName: kind.symbolName)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundStyle(kind.tintColor)
                )

            Circle()
                .fill(isOnline ? AppTheme.online : AppTheme.offline)
                .frame(width: 10, height: 10)
                .overlay(Circle().stroke(AppTheme.cardBackground, lineWidth: 2))
                .offset(x: 2, y: 2)
        }
    }
}

struct DeviceTypePickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let device: DeviceItem
    let currentManual: DeviceKind?
    let onSelect: (DeviceKind?) -> Void

    private var autoKind: DeviceKind {
        DeviceKind.infer(from: device.name)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("绑定设备 ID（改名不丢类型），仅保存在本机并同步至「流量概览」。")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(DeviceKind.selectableCases) { kind in
                        let isSelected = (currentManual == kind) || (currentManual == nil && autoKind == kind)
                        Button {
                            onSelect(kind)
                            dismiss()
                        } label: {
                            HStack(spacing: 10) {
                                DeviceKindIconBadge(kind: kind, isOnline: true, size: 34)
                                Text(kind.label)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(isSelected ? AppTheme.accent : AppTheme.textPrimary)
                                Spacer()
                            }
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? AppTheme.accentSoft : AppTheme.cardBackground)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(isSelected ? AppTheme.accent : AppTheme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)

                Button {
                    onSelect(nil)
                    dismiss()
                } label: {
                    Text("恢复自动识别（当前：\(autoKind.label)）")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AppTheme.subtleBackground))
                }
                .buttonStyle(.plain)
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top, 12)
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("设置设备类型 · \(device.name.isEmpty ? device.deviceID : device.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.fraction(0.45)])
    }
}

struct DeviceCardView: View {
    let device: DeviceItem
    let kind: DeviceKind
    let isManualKind: Bool
    let maxMainMonthGB: Double
    let isAdmin: Bool

    let onTapKindIcon: () -> Void
    let onRename: () -> Void
    let onCopySub: () -> Void
    let onResetSub: () -> Void
    let onDownloadConfig: (() -> Void)?
    let onAssign: (() -> Void)?
    let onToggleEnabled: (() -> Void)?
    let onDelete: (() -> Void)?

    private var ratio: Double {
        guard maxMainMonthGB > 0 else { return 0 }
        return min(100, (device.mainUsage.monthGB / maxMainMonthGB) * 100)
    }

    private var statusText: String {
        let rel = Formatting.relativeTime(device.lastSeen)
        return device.isEffectivelyOnline ? "在线 · \(rel)" : rel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // 顶部：可点击类型图标 + 名称/归属 + 主力用量
            HStack(alignment: .center, spacing: 11) {
                Button(action: onTapKindIcon) {
                    DeviceKindIconBadge(kind: kind, isOnline: device.isEffectivelyOnline, size: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("切换设备类型")

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(device.name.isEmpty ? device.deviceID : device.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AppTheme.textPrimary)
                            .lineLimit(1)
                        Text(isManualKind ? "\(kind.shortLabel)·手动" : kind.shortLabel)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(kind.tintColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(kind.softBackground))
                    }

                    HStack(spacing: 5) {
                        if !device.owner.isEmpty {
                            Text(device.owner)
                                .foregroundStyle(AppTheme.textSecondary)
                            Text("·")
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        Text(statusText)
                            .foregroundStyle(device.isEffectivelyOnline ? AppTheme.online : AppTheme.textMuted)
                            .monospacedDigit()
                        if !device.enabled {
                            StatusBadge(text: "已停用", foreground: AppTheme.danger, background: AppTheme.dangerSoft)
                        }
                    }
                    .font(.caption2)
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Formatting.gbNumber(device.mainUsage.monthGB)) G")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                        .monospacedDigit()
                    Text("今日 \(Formatting.gbNumber(device.mainUsage.todayGB)) G")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                        .monospacedDigit()
                }
            }

            // 相对进度条
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(AppTheme.subtleBackground)
                    Capsule()
                        .fill(device.enabled ? kind.tintColor : AppTheme.offline)
                        .frame(width: device.mainUsage.monthGB > 0 ? max(4, geo.size.width * CGFloat(ratio / 100)) : 0)
                }
            }
            .frame(height: 5)

            // 紧凑三池摘要（绝不相加）
            HStack(spacing: 8) {
                miniNode("主力", device.mainUsage.monthGB)
                miniNode("临时", device.nightUsage.monthGB)
                miniNode("Vultr", device.vultrUsage.monthGB)
                Spacer()
                if !device.withHome {
                    Text("无家宽")
                        .font(.system(size: 10))
                        .foregroundStyle(AppTheme.textMuted)
                }
            }

            Divider().overlay(AppTheme.border)

            HStack(spacing: 8) {
                Button(action: onCopySub) {
                    Label("复制订阅", systemImage: "doc.on.doc")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(AppTheme.accentSoft))
                }
                .buttonStyle(.plain)

                Button(action: onRename) {
                    Label("改名", systemImage: "pencil")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(AppTheme.subtleBackground))
                }
                .buttonStyle(.plain)

                Spacer()

                Menu {
                    Button(action: onTapKindIcon) {
                        Label("设置设备类型", systemImage: kind.symbolName)
                    }
                    Button(role: .destructive, action: onResetSub) {
                        Label("重置订阅链接", systemImage: "arrow.triangle.2.circlepath")
                    }

                    if isAdmin {
                        Divider()
                        if let onDownloadConfig {
                            Button(action: onDownloadConfig) {
                                Label("下载 Clash 配置", systemImage: "square.and.arrow.down")
                            }
                        }
                        if let onAssign {
                            Button(action: onAssign) {
                                Label("调整归属用户", systemImage: "person.badge.key")
                            }
                        }
                        if let onToggleEnabled {
                            Button(role: device.enabled ? .destructive : nil, action: onToggleEnabled) {
                                Label(device.enabled ? "停用设备" : "启用设备", systemImage: device.enabled ? "pause.circle" : "play.circle")
                            }
                        }
                        if let onDelete {
                            Button(role: .destructive, action: onDelete) {
                                Label("删除设备", systemImage: "trash")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("更多")
                            .font(.caption.weight(.medium))
                        Image(systemName: "ellipsis.circle")
                            .font(.subheadline)
                    }
                    .foregroundStyle(AppTheme.textSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                }
            }
        }
        .telemetryCard(cornerRadius: 16, padding: 14)
        .opacity(device.enabled ? 1 : 0.65)
    }

    private func miniNode(_ label: String, _ val: Double) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .foregroundStyle(AppTheme.textMuted)
            Text(String(format: "%.1fG", val))
                .foregroundStyle(AppTheme.textSecondary)
                .monospacedDigit()
        }
        .font(.system(size: 10.5))
    }
}
