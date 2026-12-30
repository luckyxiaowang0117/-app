import SwiftUI

struct DevicesView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var statsVM: StatsViewModel
    @ObservedObject var adminVM: AdminViewModel

    @State private var renamingDevice: DeviceItem?
    @State private var typePickerDevice: DeviceItem?
    @State private var assigningDevice: DeviceItem?
    @State private var resetTargetDevice: DeviceItem?
    @State private var toggleTargetDevice: DeviceItem?
    @State private var deleteTargetDevice: DeviceItem?
    @State private var shareFileURL: ShareableURL?
    @State private var showCreateDeviceSheet = false
    @State private var searchQuery: String = ""

    private var isAdmin: Bool {
        appState.user?.isAdmin == true
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    // KPI + 搜索 + 按用户筛选 + 排序
                    if let stats = statsVM.stats {
                        kpiStrip(stats)
                        controlsBar
                    }

                    if statsVM.isLoading && statsVM.stats == nil {
                        ProgressView("正在加载设备…")
                            .padding(.top, 48)
                    } else if let error = statsVM.errorMessage, statsVM.stats == nil {
                        ErrorStateCard(message: error) {
                            Task { await statsVM.loadInitial() }
                        }
                    } else {
                        let devices = displayedDevices
                        let maxMain = statsVM.maxMainMonthGB

                        if devices.isEmpty {
                            EmptyStateCard(icon: "desktopcomputer.trianglebadge.exclamationmark", message: "未找到匹配的设备")
                        } else {
                            LazyVStack(spacing: 11) {
                                ForEach(devices) { device in
                                    DeviceCardView(
                                        device: device,
                                        kind: appState.effectiveDeviceKind(for: device),
                                        isManualKind: appState.manualDeviceKind(for: device.deviceID) != nil,
                                        maxMainMonthGB: maxMain,
                                        isAdmin: isAdmin,
                                        onTapKindIcon: { typePickerDevice = device },
                                        onRename: { renamingDevice = device },
                                        onCopySub: { copySubscription(device) },
                                        onResetSub: { resetTargetDevice = device },
                                        onDownloadConfig: isAdmin ? { downloadConfig(device) } : nil,
                                        onAssign: isAdmin ? { assigningDevice = device } : nil,
                                        onToggleEnabled: isAdmin ? { toggleTargetDevice = device } : nil,
                                        onDelete: isAdmin ? { deleteTargetDevice = device } : nil
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .refreshable {
                await statsVM.refresh()
            }
            .navigationTitle("设备列表")
            .toolbar {
                if isAdmin {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showCreateDeviceSheet = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("新建设备")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await statsVM.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(statsVM.isLoading)
                    .accessibilityLabel("刷新")
                }
            }
            // 重置订阅链接（强制二次确认）
            .confirmationDialog(
                "重置订阅链接",
                isPresented: Binding(
                    get: { resetTargetDevice != nil },
                    set: { if !$0 { resetTargetDevice = nil } }
                ),
                titleVisibility: .visible,
                presenting: resetTargetDevice
            ) { device in
                Button("确认重置并复制新链接", role: .destructive) {
                    resetSubscription(device)
                }
                Button("取消", role: .cancel) {}
            } message: { device in
                Text("确定重置设备「\(device.name)」的订阅链接吗？\n\n重置后旧配置立即断开连接，必须用新订阅链接重新导入。")
            }
            // 停用 / 启用确认
            .confirmationDialog(
                (toggleTargetDevice?.enabled == true) ? "停用设备" : "启用设备",
                isPresented: Binding(
                    get: { toggleTargetDevice != nil },
                    set: { if !$0 { toggleTargetDevice = nil } }
                ),
                titleVisibility: .visible,
                presenting: toggleTargetDevice
            ) { device in
                let willEnable = !device.enabled
                Button(willEnable ? "确认启用" : "确认停用", role: willEnable ? nil : .destructive) {
                    toggleDevice(device, willEnable: willEnable)
                }
                Button("取消", role: .cancel) {}
            } message: { device in
                if device.enabled {
                    Text("停用「\(device.name)」后节点凭证立即失效，生效时节点服务将短暂重启数秒。")
                } else {
                    Text("启用「\(device.name)」后原配置将恢复访问，生效时节点服务将短暂重启数秒。")
                }
            }
            // 删除设备确认
            .confirmationDialog(
                "删除设备",
                isPresented: Binding(
                    get: { deleteTargetDevice != nil },
                    set: { if !$0 { deleteTargetDevice = nil } }
                ),
                titleVisibility: .visible,
                presenting: deleteTargetDevice
            ) { device in
                Button("确认删除", role: .destructive) {
                    deleteDevice(device)
                }
                Button("取消", role: .cancel) {}
            } message: { device in
                Text("确定删除「\(device.name)」（\(device.owner)）吗？删除后凭证立即失效、历史用量一并清除，且不可恢复。")
            }
            .sheet(item: $typePickerDevice) { device in
                DeviceTypePickerSheet(
                    device: device,
                    currentManual: appState.manualDeviceKind(for: device.deviceID)
                ) { selected in
                    appState.setDeviceKind(selected, for: device.deviceID)
                    appState.showToast(
                        selected.map { "已设为\($0.label)" } ?? "已恢复自动识别",
                        kind: .success
                    )
                }
            }
            .sheet(item: $renamingDevice) { device in
                RenameDeviceSheet(
                    device: device,
                    currentManualKind: appState.manualDeviceKind(for: device.deviceID)
                ) { newName, chosenKind in
                    if newName != device.name {
                        try await statsVM.renameDevice(deviceID: device.deviceID, newName: newName)
                    }
                    appState.setDeviceKind(chosenKind, for: device.deviceID)
                    appState.showToast("设备信息已更新", kind: .success)
                }
            }
            .sheet(item: $assigningDevice) { device in
                AssignDeviceSheet(
                    device: device,
                    usernames: mergedOwnerUsernames
                ) { targetUser in
                    try await statsVM.assignDevice(deviceID: device.deviceID, username: targetUser)
                    await adminVM.refresh()
                    appState.showToast("已归属至 \(targetUser)", kind: .success)
                }
            }
            .sheet(isPresented: $showCreateDeviceSheet) {
                CreateDeviceSheet(
                    usernames: mergedOwnerUsernames,
                    defaultUsername: statsVM.ownerFilter != "ALL" ? statsVM.ownerFilter : (appState.user?.username ?? "")
                ) { owner, name, withHome, chosenKind in
                    let createdID = try await adminVM.createDevice(username: owner, name: name, withHome: withHome)
                    if let chosenKind, let createdID, !createdID.isEmpty {
                        appState.setDeviceKind(chosenKind, for: createdID)
                    }
                    await statsVM.refresh()
                    appState.showToast("设备已创建", kind: .success)
                }
            }
            .sheet(item: $shareFileURL) { item in
                ShareSheet(items: [item.url])
            }
        }
    }

    private var mergedOwnerUsernames: [String] {
        if !adminVM.users.isEmpty {
            return adminVM.users.map(\.username)
        }
        return statsVM.availableOwners
    }

    private var displayedDevices: [DeviceItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return statsVM.filteredAndSortedDevices }
        return statsVM.filteredAndSortedDevices.filter {
            $0.name.lowercased().contains(q)
                || $0.owner.lowercased().contains(q)
                || $0.deviceID.lowercased().contains(q)
        }
    }

    private func kpiStrip(_ stats: StatsResponse) -> some View {
        let list = displayedDevices
        let monthSum = list.reduce(0) { $0 + $1.mainUsage.monthGB }
        let todaySum = list.reduce(0) { $0 + $1.mainUsage.todayGB }
        return HStack(spacing: 8) {
            kpiBox("\(stats.summary.totalDevices)", "总设备", AppTheme.textPrimary)
            kpiBox("\(stats.summary.onlineDevices)", "当前在线", AppTheme.online)
            kpiBox(String(format: "%.1fG", monthSum), "本月主力", AppTheme.accent)
            kpiBox(String(format: "%.1fG", todaySum), "今日主力", AppTheme.textPrimary)
        }
    }

    private func kpiBox(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.system(size: 9.5))
                .foregroundStyle(AppTheme.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AppTheme.cardBackground))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(AppTheme.border, lineWidth: 1))
    }

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: 9) {
            // 搜索框
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
                TextField("搜索设备名或归属用户…", text: $searchQuery)
                    .font(.subheadline)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AppTheme.cardBackground))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(AppTheme.border, lineWidth: 1))

            // 按用户筛选（保留仅按用户筛选）
            if isAdmin && !statsVM.availableOwners.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterPill(title: "全部用户", value: "ALL")
                        ForEach(statsVM.availableOwners, id: \.self) { owner in
                            filterPill(title: owner, value: owner)
                        }
                    }
                }
            }

            // 提示 + 排序
            HStack {
                Text("轻点设备图标或「改名」即可修改类型")
                    .font(.system(size: 10.5))
                    .foregroundStyle(AppTheme.textMuted)

                Spacer()

                Menu {
                    ForEach(DeviceSortOption.allCases) { opt in
                        Button {
                            statsVM.sortOption = opt
                        } label: {
                            HStack {
                                Text(opt.title)
                                if statsVM.sortOption == opt {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 10))
                        Text(statsVM.sortOption.title)
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(AppTheme.accent)
                }
            }
        }
    }

    private func filterPill(title: String, value: String) -> some View {
        let active = statsVM.ownerFilter == value
        return Button {
            statsVM.ownerFilter = value
        } label: {
            Text(title)
                .font(.caption.weight(active ? .semibold : .medium))
                .foregroundStyle(active ? AppTheme.accent : AppTheme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(active ? AppTheme.accentSoft : AppTheme.cardBackground)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(active ? Color.clear : AppTheme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 动作执行

    private func copySubscription(_ device: DeviceItem) {
        Task {
            do {
                _ = try await statsVM.copySubscriptionLink(deviceID: device.deviceID)
                appState.showToast("订阅链接已复制", kind: .success)
            } catch {
                appState.showToast(error.localizedDescription, kind: .error)
            }
        }
    }

    private func resetSubscription(_ device: DeviceItem) {
        Task {
            do {
                _ = try await statsVM.resetSubscriptionLink(deviceID: device.deviceID)
                appState.showToast("订阅链接已重置并复制", kind: .success)
            } catch {
                appState.showToast(error.localizedDescription, kind: .error)
            }
        }
    }

    private func downloadConfig(_ device: DeviceItem) {
        Task {
            do {
                let fileURL = try await statsVM.downloadConfig(device: device)
                shareFileURL = ShareableURL(url: fileURL)
            } catch {
                appState.showToast(error.localizedDescription, kind: .error)
            }
        }
    }

    private func toggleDevice(_ device: DeviceItem, willEnable: Bool) {
        Task {
            do {
                try await statsVM.setDeviceEnabled(deviceID: device.deviceID, enabled: willEnable)
                appState.showToast(willEnable ? "设备已启用" : "设备已停用", kind: .success)
            } catch {
                appState.showToast(error.localizedDescription, kind: .error)
            }
        }
    }

    private func deleteDevice(_ device: DeviceItem) {
        Task {
            do {
                try await statsVM.deleteDevice(deviceID: device.deviceID)
                await adminVM.refresh()
                appState.showToast("设备已删除", kind: .success)
            } catch {
                appState.showToast(error.localizedDescription, kind: .error)
            }
        }
    }
}
