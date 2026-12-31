import AppKit
import Foundation

@MainActor
final class MacStatsViewModel: ObservableObject {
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
        for d in devices where !d.owner.isEmpty && !seen.contains(d.owner) {
            seen.append(d.owner)
        }
        return seen
    }

    var filteredAndSortedDevices: [DeviceItem] {
        guard let devices = stats?.devices else { return [] }
        let list = ownerFilter == "ALL" ? devices : devices.filter { $0.owner == ownerFilter }
        return list.sorted { a, b in
            switch sortOption {
            case .today:
                if a.mainUsage.todayGB != b.mainUsage.todayGB { return a.mainUsage.todayGB > b.mainUsage.todayGB }
                return a.mainUsage.monthGB > b.mainUsage.monthGB
            case .lastSeen:
                if a.isEffectivelyOnline != b.isEffectivelyOnline { return a.isEffectivelyOnline && !b.isEffectivelyOnline }
                let ta = Formatting.parseISO(a.lastSeen)?.timeIntervalSince1970 ?? 0
                let tb = Formatting.parseISO(b.lastSeen)?.timeIntervalSince1970 ?? 0
                if ta != tb { return ta > tb }
                return a.mainUsage.monthGB > b.mainUsage.monthGB
            case .month:
                return a.mainUsage.monthGB > b.mainUsage.monthGB
            }
        }
    }

    func reset() {
        months = []
        selectedMonth = ""
        stats = nil
        errorMessage = nil
        ownerFilter = "ALL"
    }

    func loadInitial() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let mTask = MacAPIClient.shared.fetchMonths()
            async let sTask = MacAPIClient.shared.fetchStats(month: selectedMonth.isEmpty ? nil : selectedMonth)
            let (m, s) = try await (mTask, sTask)
            months = m
            stats = s
            selectedMonth = s.month
            if months.isEmpty && !selectedMonth.isEmpty { months = [selectedMonth] }
        } catch is CancellationError {
            // ignore
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refresh(month: String? = nil, silent: Bool = false) async {
        let target = month ?? (selectedMonth.isEmpty ? nil : selectedMonth)
        if let month { selectedMonth = month }
        if !silent {
            isLoading = true
            errorMessage = nil
        }
        defer { if !silent { isLoading = false } }

        do {
            let s = try await MacAPIClient.shared.fetchStats(month: target)
            stats = s
            selectedMonth = s.month
        } catch is CancellationError {
            // ignore
        } catch {
            if !silent { errorMessage = error.localizedDescription }
        }
    }

    func copySubscription(deviceID: String) async throws {
        let url = try await MacAPIClient.shared.fetchSubscription(deviceID: deviceID)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
    }

    func resetSubscription(deviceID: String) async throws {
        let url = try await MacAPIClient.shared.resetSubscription(deviceID: deviceID)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
    }

    func renameDevice(deviceID: String, name: String) async throws {
        try await MacAPIClient.shared.renameDevice(deviceID: deviceID, name: name)
        await refresh()
    }

    func assignDevice(deviceID: String, username: String) async throws {
        try await MacAPIClient.shared.assignDevice(deviceID: deviceID, username: username)
        await refresh()
    }

    func setDeviceEnabled(deviceID: String, enabled: Bool) async throws {
        try await MacAPIClient.shared.setDeviceEnabled(deviceID: deviceID, enabled: enabled)
        await refresh()
    }

    func deleteDevice(deviceID: String) async throws {
        try await MacAPIClient.shared.deleteDevice(deviceID: deviceID)
        await refresh()
    }

    func setPoolUsed(server: String, month: String, usedGB: Double) async throws {
        try await MacAPIClient.shared.setPoolUsed(server: server, month: month, usedGB: usedGB)
        await refresh(month: month)
    }

    func saveConfigYAML(device: DeviceItem) async throws -> Bool {
        let (data, filename) = try await MacAPIClient.shared.fetchDeviceConfigYAML(deviceID: device.deviceID, fallbackName: "\(device.owner)-\(device.name)")
        let panel = NSSavePanel()
        panel.nameFieldStringValue = filename
        panel.canCreateDirectories = true
        let response = await panel.begin()
        guard response == .OK, let url = panel.url else { return false }
        try data.write(to: url, options: .atomic)
        return true
    }
}

@MainActor
final class MacAdminViewModel: ObservableObject {
    @Published var users: [AdminUserItem] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    func reset() {
        users = []
        errorMessage = nil
    }

    func refresh() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            users = try await MacAPIClient.shared.fetchAdminUsers()
        } catch is CancellationError {
            // ignore
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createUser(username: String, role: String) async throws {
        try await MacAPIClient.shared.createUser(username: username, role: role)
        await refresh()
    }

    func resetPassword(username: String) async throws {
        try await MacAPIClient.shared.resetUserPassword(username: username)
        await refresh()
    }

    func setEnabled(username: String, enabled: Bool) async throws {
        try await MacAPIClient.shared.setUserEnabled(username: username, enabled: enabled)
        await refresh()
    }

    func deleteUser(username: String) async throws {
        try await MacAPIClient.shared.deleteUser(username: username)
        await refresh()
    }

    @discardableResult
    func createDevice(username: String, name: String, withHome: Bool) async throws -> String? {
        let deviceID = try await MacAPIClient.shared.createDevice(username: username, name: name, withHome: withHome)
        await refresh()
        return deviceID
    }
}
