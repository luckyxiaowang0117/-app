import SwiftUI

struct DeviceCardView: View {
    let device: DeviceItem
    let maxMainMonthGB: Double
    let isAdmin: Bool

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
        VStack(alignment: .leading, spacing: 12) {
            // 顶部：设备名 + 标签 + 在线状态
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(device.name.isEmpty ? device.deviceID : device.name)
                        .font(.headline)
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(2)

                    HStack(spacing: 6) {
                        if isAdmin && !device.owner.isEmpty {
                            StatusBadge(text: device.owner)
                        }
                        if !device.enabled {
                            StatusBadge(text: "已停用", foreground: AppTheme.danger, background: AppTheme.dangerSoft)
                        }
                        if !device.withHome {
                            StatusBadge(text: "无家宽", foreground: AppTheme.textMuted, background: AppTheme.subtleBackground)
                        }
                    }
                }

                Spacer(minLength: 8)

                HStack(spacing: 5) {
                    Circle()
                        .fill(device.isEffectivelyOnline ? AppTheme.online : AppTheme.offline)
                        .frame(width: 7, height: 7)
                        .shadow(color: device.isEffectivelyOnline ? AppTheme.online.opacity(0.6) : .clear, radius: 4)
                    Text(statusText)
                        .font(.caption.weight(device.isEffectivelyOnline ? .medium : .regular))
                        .foregroundStyle(device.isEffectivelyOnline ? AppTheme.online : AppTheme.textMuted)
                        .monospacedDigit()
                }
                .padding(.top, 3)
            }

            // 日本主力大数字
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("日本主力")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)
                Text(Formatting.gbNumber(device.mainUsage.monthGB))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .monospacedDigit()
                Text("GB")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
            }

            // 相对进度条
            ProgressBarTrack(percentage: device.mainUsage.monthGB > 0 ? max(ratio, 2) : 0, height: 5, forceMuted: !device.enabled)

            // 三行固定节点明细（互不相加）
            VStack(spacing: 6) {
                nodeRow(label: "日本主力", usage: device.mainUsage)
                nodeRow(label: "临时节点", usage: device.nightUsage)
                nodeRow(label: "店内节点", usage: device.vultrUsage)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.innerRadius, style: .continuous)
                    .fill(AppTheme.subtleBackground)
            )

            // 快捷操作栏
            Divider().overlay(AppTheme.border)

            HStack(spacing: 8) {
                Button(action: onCopySub) {
                    Label("复制订阅", systemImage: "doc.on.doc")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(AppTheme.accentSoft)
                        )
                }
                .buttonStyle(.plain)

                Button(action: onRename) {
                    Label("改名", systemImage: "pencil")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(AppTheme.subtleBackground)
                        )
                }
                .buttonStyle(.plain)

                Spacer()

                Menu {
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
                    HStack(spacing: 4) {
                        Text("更多")
                            .font(.caption.weight(.medium))
                        Image(systemName: "ellipsis.circle")
                            .font(.subheadline)
                    }
                    .foregroundStyle(AppTheme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
            }
        }
        .telemetryCard(padding: 16)
        .opacity(device.enabled ? 1 : 0.65)
    }

    private func nodeRow(label: String, usage: ServerUsage) -> some View {
        HStack {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.textSecondary)
            Spacer()
            Text("本月 \(Formatting.gb(usage.monthGB))")
                .font(.caption)
                .foregroundStyle(AppTheme.textPrimary)
                .monospacedDigit()
            Text("·")
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
            Text("今日 \(Formatting.gb(usage.todayGB))")
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
                .monospacedDigit()
        }
    }
}
