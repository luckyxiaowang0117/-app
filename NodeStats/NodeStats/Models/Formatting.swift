import Foundation

enum Formatting {
    private static let gbFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.groupingSeparator = ","
        return f
    }()

    private static let intFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.maximumFractionDigits = 0
        f.groupingSeparator = ","
        return f
    }()

    private static let isoWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let shortDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M 月 d 日"
        return f
    }()

    private static let fullDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let updatedTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    /// GB 数值（保留两位小数，千分位）
    static func gbNumber(_ value: Double) -> String {
        let safe = value.isFinite ? max(0, value) : 0
        return gbFormatter.string(from: NSNumber(value: safe)) ?? String(format: "%.2f", safe)
    }

    static func gb(_ value: Double) -> String {
        "\(gbNumber(value)) GB"
    }

    /// 流量池总量（整数省略小数点）
    static func poolTotalGB(_ value: Double) -> String {
        let safe = value.isFinite ? max(0, value) : 0
        if abs(safe.rounded() - safe) < 0.001 {
            let formatted = intFormatter.string(from: NSNumber(value: Int(safe.rounded()))) ?? "\(Int(safe))"
            return "\(formatted) GB"
        }
        return gb(safe)
    }

    /// 百分比（保留一位小数）
    static func percent(_ value: Double) -> String {
        let safe = value.isFinite ? max(0, value) : 0
        return String(format: "%.1f%%", safe)
    }

    /// 美元金额，例如 $12.34 或 -$5.00
    static func usd(_ value: Double) -> String {
        let prefix = value < 0 ? "-$" : "$"
        return String(format: "%@%.2f", prefix, abs(value))
    }

    static func parseISO(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        return isoWithFractional.date(from: value) ?? isoStandard.date(from: value)
    }

    /// 相对时间：刚刚 / x 分钟前 / x 小时前 / M 月 d 日 / 从未在线
    static func relativeTime(_ isoString: String?) -> String {
        guard let isoString, !isoString.isEmpty else { return "从未在线" }
        guard let date = parseISO(isoString) else { return isoString }
        let diff = Date().timeIntervalSince(date)
        if diff < 60 {
            return "刚刚"
        }
        let minutes = Int(diff / 60)
        if minutes < 60 {
            return "\(minutes) 分钟前"
        }
        let hours = Int(minutes / 60)
        if hours < 24 {
            return "\(hours) 小时前"
        }
        let cal = Calendar.current
        if cal.component(.year, from: date) == cal.component(.year, from: Date()) {
            return shortDateFormatter.string(from: date)
        }
        return fullDateFormatter.string(from: date)
    }

    static func clockTime(_ isoString: String?) -> String {
        guard let date = parseISO(isoString) else { return "—" }
        return updatedTimeFormatter.string(from: date)
    }

    /// YYYY-MM 转为中文标签
    static func monthLabel(_ ym: String, isCurrent: Bool) -> String {
        let parts = ym.split(separator: "-")
        guard parts.count == 2, let m = Int(parts[1]) else { return ym }
        let base = "\(parts[0]) 年 \(m) 月"
        return isCurrent ? "\(base)（本月）" : base
    }

    /// YYYY-MM-DD 转为 "M月d日"
    static func resetDateShort(_ ymd: String) -> String {
        let parts = ymd.prefix(10).split(separator: "-")
        guard parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]) else {
            return ymd
        }
        return "\(m)月\(d)日"
    }

    /// 倒计时 MM:SS 或 H:MM:SS
    static func countdown(remainingSeconds: TimeInterval) -> String {
        let total = max(0, Int(ceil(remainingSeconds)))
        let minutes = total / 60
        let seconds = total % 60
        if minutes >= 60 {
            let hours = minutes / 60
            let remMin = minutes % 60
            return String(format: "%d:%02d:%02d", hours, remMin, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
