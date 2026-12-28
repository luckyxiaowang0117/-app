import SwiftUI

struct DevicesView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var statsVM: StatsViewModel
    @ObservedObject var adminVM: AdminViewModel

    @State private var renamingDevice: DeviceItem?
    @State private var assigningDevice: DeviceItem?
    @State private var resetTargetDevice: DeviceItem?
    @State private var toggleTargetDevice: DeviceItem?
    @State private var deleteTargetDevice: DeviceItem?
    @State private var shareFileURL: ShareableURL?
    @State private var showCreateDeviceSheet = false

    private var isAdmin: Bool {
        appState.user?.isAdmin == true
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    // 筛选与排序
                    if statsVM.stats != nil {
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
                        let devices = statsVM.filteredAndSortedDevices
                        let maxMain = statsVM.maxMainMonthGB

                        if devices.isEmpty {
                            EmptyStateCard(icon: "desktopcomputer.trianglebadge.exclamationmark", message: "暂无设备数据")
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(devices) { device in
                                    DeviceCardView(
                                        device: device,
                                        maxMainMonthGB: maxMain,
                                        isAdmin: isAdmin,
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
            .sheet(item: $renamingDevice) { device in
                RenameDeviceSheet(device: device) { newName in
                    try await statsVM.renameDevice(deviceID: device.deviceID, newName: newName)
                    appState.showToast("设备名称已更新", kind: .success)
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
                ) { owner, name, withHome in
                    let _ = try await adminVM.createDevice(username: owner, name: name, withHome: withHome)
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

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(statsVM.filteredAndSortedDevices.count) 台设备")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
                    .monospacedDigit()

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
                            .font(.caption2)
                        Text(statsVM.sortOption.title)
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(AppTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AppTheme.cardBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(AppTheme.border, lineWidth: 1)
                    )
                }
            }

            if isAdmin && !statsVM.availableOwners.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterPill(title: "全部", value: "ALL")
                        ForEach(statsVM.availableOwners, id: \.self) { owner in
                            filterPill(title: owner, value: owner)
                        }
                    }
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
