import SwiftUI

struct PoolCardView: View {
    let pool: PoolInfo
    let todayGB: Double?
    let isHistorical: Bool
    let isAdmin: Bool
    var onCalibrate: (() -> Void)?

    private var pct: Double { pool.usagePercentage }

    private var poolNote: String {
        if pool.manualCalibrated {
            return "管理员已校准"
        }
        if pool.baselineGB > 0.01 && !pool.isOfficial {
            return "含基线 \(Formatting.gb(pool.baselineGB))"
        }
        return "流量池总量"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 标题 + 百分比徽章
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pool.label)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text(isHistorical ? "当月用量" : "本月用量")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }

                Spacer()

                if pool.throttled == true {
                    StatusBadge(text: "已限速", foreground: AppTheme.danger, background: AppTheme.dangerSoft)
                }

                StatusBadge(
                    text: Formatting.percent(pct),
                    foreground: pct >= 80 ? AppTheme.barTint(for: pct) : AppTheme.textSecondary,
                    background: pct >= 95 ? AppTheme.dangerSoft : (pct >= 80 ? AppTheme.warningSoft : AppTheme.subtleBackground)
                )
                .monospacedDigit()
            }

            // 大数字：已用 / 总量
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Formatting.gbNumber(pool.usedGB))
                    .font(.system(.largeTitle, design: .default).weight(.bold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .monospacedDigit()
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)

                Text("GB")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)

                Text("/ \(Formatting.poolTotalGB(pool.totalGB))")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .monospacedDigit()
                    .lineLimit(1)
            }

            // 进度条
            ProgressBarTrack(percentage: pct, height: 8)

            // 今日 / 剩余
            HStack {
                HStack(spacing: 6) {
                    Text(poolNote)
                        .foregroundStyle(AppTheme.textSecondary)
                    if let todayGB, !isHistorical {
                        Text("·")
                            .foregroundStyle(AppTheme.textMuted)
                        Text("今日 \(Formatting.gb(todayGB))")
                            .foregroundStyle(AppTheme.textSecondary)
                            .monospacedDigit()
                    }
                }
                .font(.caption)

                Spacer(minLength: 8)

                Text("剩余 \(Formatting.gb(pool.remainingGB))")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
                    .monospacedDigit()
            }

            // 来源标注
            HStack(spacing: 6) {
                Image(systemName: pool.isOfficial ? "checkmark.seal.fill" : "waveform.path.ecg")
                    .font(.caption2)
                    .foregroundStyle(pool.isOfficial ? AppTheme.accent : AppTheme.textMuted)
                Text(pool.isOfficial ? "\(pool.sourceBadgeText)（\(pool.accountDisplayName)）" : pool.sourceBadgeText)
                    .font(.caption)
                    .foregroundStyle(pool.isOfficial ? AppTheme.textSecondary : AppTheme.textMuted)

                Spacer()

                if pool.isOfficial, let fetched = pool.officialFetchedAt {
                    Text("更新 \(Formatting.clockTime(fetched))")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textMuted)
                        .monospacedDigit()
                }
            }

            // Vultr 账户金额（有则显示）
            if pool.balance != nil || pool.pendingCharges != nil {
                HStack(spacing: 12) {
                    if let balance = pool.balance {
                        Label {
                            Text("余额 \(Formatting.usd(balance))")
                                .monospacedDigit()
                        } icon: {
                            Image(systemName: "dollarsign.circle")
                        }
                        .font(.caption)
                        .foregroundStyle(AppTheme.textSecondary)
                    }
                    if let pending = pool.pendingCharges {
                        Text("待扣费 \(Formatting.usd(pending))")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .monospacedDigit()
                    }
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppTheme.subtleBackground)
                )
            }

            // 重置倒计时 + 管理员修正入口
            if !isHistorical || isAdmin {
                Divider()
                    .overlay(AppTheme.border)

                HStack(alignment: .center) {
                    if !isHistorical {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.caption2)
                            Text("倒计时 \(pool.daysLeft) 天（\(Formatting.resetDateShort(pool.resetDate))重置）")
                                .monospacedDigit()
                        }
                        .font(.caption)
                        .foregroundStyle(AppTheme.textMuted)
                    } else {
                        Text("历史月份（每月 \(pool.resetDay) 日重置）")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }

                    Spacer(minLength: 8)

                    if isAdmin, let onCalibrate {
                        Button(action: onCalibrate) {
                            Label("修正实际用量", systemImage: "slider.horizontal.3")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(AppTheme.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(AppTheme.accentSoft)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .telemetryCard(padding: 18)
    }
}
