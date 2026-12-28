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

    private static let clockFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    static func gbNumber(_ value: Double) -> String {
        gbFormatter.string(from: NSNumber(value: value.isFinite ? max(0, value) : 0)) ?? String(format: "%.2f", value)
    }

    static func gb(_ value: Double) -> String { "\(gbNumber(value)) GB" }

    static func poolTotalGB(_ value: Double) -> String {
        let safe = value.isFinite ? max(0, value) : 0
        if abs(safe.rounded() - safe) < 0.001 {
            return "\(intFormatter.string(from: NSNumber(value: Int(safe.rounded()))) ?? "\(Int(safe))") GB"
        }
        return gb(safe)
    }

    static func percent(_ value: Double) -> String {
        String(format: "%.1f%%", value.isFinite ? max(0, value) : 0)
    }

    static func usd(_ value: Double) -> String {
        String(format: "%@%.2f", value < 0 ? "-$" : "$", abs(value))
    }

    static func parseISO(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        return isoWithFractional.date(from: value) ?? isoStandard.date(from: value)
    }

    static func relativeTime(_ isoString: String?) -> String {
        guard let isoString, !isoString.isEmpty else { return "从未在线" }
        guard let date = parseISO(isoString) else { return isoString }
        let diff = Date().timeIntervalSince(date)
        if diff < 60 { return "刚刚" }
        let min = Int(diff / 60)
        if min < 60 { return "\(min) 分钟前" }
        let hr = min / 60
        if hr < 24 { return "\(hr) 小时前" }
        return shortDateFormatter.string(from: date)
    }

    static func clockTime(_ isoString: String?) -> String {
        guard let date = parseISO(isoString) else { return "—" }
        return clockFormatter.string(from: date)
    }

    static func monthLabel(_ ym: String, isCurrent: Bool) -> String {
        let parts = ym.split(separator: "-")
        guard parts.count == 2, let m = Int(parts[1]) else { return ym }
        return isCurrent ? "\(parts[0]) 年 \(m) 月（本月）" : "\(parts[0]) 年 \(m) 月"
    }

    static func resetDateShort(_ ymd: String) -> String {
        let parts = ymd.prefix(10).split(separator: "-")
        guard parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]) else { return ymd }
        return "\(m)月\(d)日"
    }

    static func countdown(remainingSeconds: TimeInterval) -> String {
        let total = max(0, Int(ceil(remainingSeconds)))
        let m = total / 60
        let s = total % 60
        if m >= 60 { return String(format: "%d:%02d:%02d", m / 60, m % 60, s) }
        return String(format: "%02d:%02d", m, s)
    }
}
