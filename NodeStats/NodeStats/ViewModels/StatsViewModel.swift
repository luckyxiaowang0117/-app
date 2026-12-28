import Foundation
import UIKit
import WidgetKit

@MainActor
final class StatsViewModel: ObservableObject {
    @Published var months: [String] = []
    @Published var selectedMonth: String = ""
    @Published var stats: StatsResponse?
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    @Published var ownerFilter: String = "ALL"
    @Published var sortOption: DeviceSortOption = .month

    var isHistoricalMonth: Bool {
        guard let latest = months.first, !selectedMonth.isEmpty else { return false }
        return selectedMonth != latest
    }

    var availableOwners: [String] {
        guard let devices = stats?.devices else { return [] }
        var seen: [String] = []
        var hasUnassigned = false
        for d in devices {
            if d.owner.isEmpty { continue }
            if d.owner == "未归属" {
                hasUnassigned = true
                continue
            }
            if !seen.contains(d.owner) {
                seen.append(d.owner)
            }
        }
        if hasUnassigned {
            seen.append("未归属")
        }
        return seen
    }

    var filteredAndSortedDevices: [DeviceItem] {
        guard let devices = stats?.devices else { return [] }
        let filtered: [DeviceItem]
        if ownerFilter == "ALL" {
            filtered = devices
        } else {
            filtered = devices.filter { $0.owner == ownerFilter }
        }

        return filtered.sorted { a, b in
            switch sortOption {
            case .today:
                if a.mainUsage.todayGB != b.mainUsage.todayGB {
                    return a.mainUsage.todayGB > b.mainUsage.todayGB
                }
                return a.mainUsage.monthGB > b.mainUsage.monthGB
            case .lastSeen:
                if a.isEffectivelyOnline != b.isEffectivelyOnline {
                    return a.isEffectivelyOnline && !b.isEffectivelyOnline
                }
                let ta = Formatting.parseISO(a.lastSeen)?.timeIntervalSince1970 ?? 0
                let tb = Formatting.parseISO(b.lastSeen)?.timeIntervalSince1970 ?? 0
                if ta != tb { return ta > tb }
                return a.mainUsage.monthGB > b.mainUsage.monthGB
            case .month:
                return a.mainUsage.monthGB > b.mainUsage.monthGB
            }
        }
    }

    var maxMainMonthGB: Double {
        filteredAndSortedDevices.map(\.mainUsage.monthGB).max() ?? 0
    }

    func loadInitial() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let monthsTask = APIClient.shared.fetchMonths()
            async let statsTask = APIClient.shared.fetchStats(month: selectedMonth.isEmpty ? nil : selectedMonth)
            let (fetchedMonths, fetchedStats) = try await (monthsTask, statsTask)
            months = fetchedMonths
            stats = fetchedStats
            selectedMonth = fetchedStats.month
            if months.isEmpty && !selectedMonth.isEmpty {
                months = [selectedMonth]
            }
            validateOwnerFilter()
            syncWidgetSnapshotIfCurrentMonth(fetchedStats)
        } catch is CancellationError {
            // 视图切换或下拉手势中断时忽略取消错误
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refresh(month: String? = nil) async {
        let target = month ?? (selectedMonth.isEmpty ? nil : selectedMonth)
        if let month {
            selectedMonth = month
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let fetched = try await APIClient.shared.fetchStats(month: target)
            stats = fetched
            selectedMonth = fetched.month
            validateOwnerFilter()
            syncWidgetSnapshotIfCurrentMonth(fetched)
        } catch is CancellationError {
            // 下拉刷新手势中断或任务取消时不展示错误提示
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func validateOwnerFilter() {
        if ownerFilter != "ALL" && !availableOwners.contains(ownerFilter) {
            ownerFilter = "ALL"
        }
    }

    private func syncWidgetSnapshotIfCurrentMonth(_ response: StatsResponse) {
        // 仅在查看本月数据时更新桌面小组件，避免切到历史月份覆盖实时显示
        if let latest = months.first, response.month != latest {
            return
        }
        let shortNames: [String: String] = [
            "main": "日本主力",
            "night": "临时节点",
            "vultr": "店内 Vultr"
        ]
        let pools = response.orderedPools.map { item in
            WidgetPoolSnapshot(
                server: item.pool.server,
                shortLabel: shortNames[item.pool.server] ?? item.pool.label,
                usedGB: item.pool.usedGB,
                totalGB: item.pool.totalGB,
                remainingGB: item.pool.remainingGB,
                daysLeft: item.pool.daysLeft,
                throttled: item.pool.throttled == true
            )
        }

        // 按用户聚合今日日本主力用量与最活跃的 2 台设备
        var grouped: [String: [DeviceItem]] = [:]
        var ownerOrder: [String] = []
        for device in response.devices {
            let key = device.owner.isEmpty ? response.username : device.owner
            if grouped[key] == nil {
                grouped[key] = []
                ownerOrder.append(key)
            }
            grouped[key]?.append(device)
        }

        func makeSummary(username: String, displayName: String, list: [DeviceItem], includeOwnerInDevice: Bool) -> WidgetUserSummary {
            let todaySum = list.reduce(0.0) { $0 + $1.mainUsage.todayGB }
            let onlineCnt = list.filter(\.isEffectivelyOnline).count
            let top = list.sorted { a, b in
                if a.mainUsage.todayGB != b.mainUsage.todayGB {
                    return a.mainUsage.todayGB > b.mainUsage.todayGB
                }
                if a.isEffectivelyOnline != b.isEffectivelyOnline {
                    return a.isEffectivelyOnline && !b.isEffectivelyOnline
                }
                return a.mainUsage.monthGB > b.mainUsage.monthGB
            }
            .prefix(2)
            .map { dev in
                let baseName = dev.name.isEmpty ? dev.deviceID : dev.name
                let label = includeOwnerInDevice && !dev.owner.isEmpty ? "\(baseName) (\(dev.owner))" : baseName
                return WidgetDeviceActivity(
                    deviceID: dev.deviceID,
                    displayName: label,
                    todayMainGB: dev.mainUsage.todayGB,
                    online: dev.isEffectivelyOnline
                )
            }
            return WidgetUserSummary(
                username: username,
                displayName: displayName,
                todayMainGB: todaySum,
                onlineDevices: onlineCnt,
                totalDevices: list.count,
                topDevices: Array(top)
            )
        }

        var userSummaries: [WidgetUserSummary] = ownerOrder.compactMap { owner in
            guard let list = grouped[owner] else { return nil }
            return makeSummary(username: owner, displayName: owner, list: list, includeOwnerInDevice: false)
        }
        if response.role == "admin" && ownerOrder.count > 1 {
            userSummaries.append(
                makeSummary(
                    username: WidgetConstants.allUsersID,
                    displayName: "全部用户",
                    list: response.devices,
                    includeOwnerInDevice: true
                )
            )
        }

        let snapshot = WidgetSnapshot(
            updatedAt: Formatting.parseISO(response.updatedAt) ?? Date(),
            onlineDevices: response.summary.onlineDevices,
            totalDevices: response.summary.totalDevices,
            pools: pools,
            users: userSummaries,
            defaultUsername: response.username
        )
        WidgetDataStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - 设备操作

    func copySubscriptionLink(deviceID: String) async throws -> String {
        let fullURL = try await APIClient.shared.fetchSubscription(deviceID: deviceID)
        UIPasteboard.general.string = fullURL
        return fullURL
    }

    func resetSubscriptionLink(deviceID: String) async throws -> String {
        let fullURL = try await APIClient.shared.resetSubscription(deviceID: deviceID)
        UIPasteboard.general.string = fullURL
        return fullURL
    }

    func renameDevice(deviceID: String, newName: String) async throws {
        try await APIClient.shared.renameDevice(deviceID: deviceID, name: newName)
        await refresh()
    }

    func assignDevice(deviceID: String, username: String) async throws {
        try await APIClient.shared.assignDevice(deviceID: deviceID, username: username)
        await refresh()
    }

    func setDeviceEnabled(deviceID: String, enabled: Bool) async throws {
        try await APIClient.shared.setDeviceEnabled(deviceID: deviceID, enabled: enabled)
        await refresh()
    }

    func deleteDevice(deviceID: String) async throws {
        try await APIClient.shared.deleteDevice(deviceID: deviceID)
        await refresh()
    }

    func setPoolUsed(server: String, month: String, usedGB: Double) async throws {
        _ = try await APIClient.shared.setPoolUsed(server: server, month: month, usedGB: usedGB)
        await refresh(month: month)
    }

    func downloadConfig(device: DeviceItem) async throws -> URL {
        try await APIClient.shared.downloadDeviceConfigFile(
            deviceID: device.deviceID,
            fallbackName: "\(device.owner)-\(device.name)"
        )
    }
}
