import Charts
import SwiftUI

struct MacMainWindowView: View {
    @EnvironmentObject private var appState: MacAppState

    var body: some View {
        MainSplitContainer(statsVM: appState.statsVM, adminVM: appState.adminVM)
    }
}

private enum DeviceStatusFilter: String, CaseIterable, Identifiable {
    case all, online, disabled
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "全部"
        case .online: return "仅在线"
        case .disabled: return "已停用"
        }
    }
}

private struct MainSplitContainer: View {
    @EnvironmentObject private var appState: MacAppState
    @ObservedObject var statsVM: MacStatsViewModel
    @ObservedObject var adminVM: MacAdminViewModel

    @State private var calibratingPool: PoolInfo?
    @State private var detailPool: PoolInfo?
    @State private var renamingDevice: DeviceItem?
    @State private var typePickerDeviceID: String?
    @State private var assigningDevice: DeviceItem?
    @State private var showCreateUser = false
    @State private var showCreateDevice = false
    @State private var createDeviceOwner = ""
    @State private var resetSubTarget: DeviceItem?
    @State private var deleteDeviceTarget: DeviceItem?
    @State private var toggleUserTarget: AdminUserItem?
    @State private var deleteUserTarget: AdminUserItem?
    @State private var showChangePW = false

    @State private var chartPoolKey: String = "main"
    @State private var selectedBarID: String?
    @State private var chartAnimateSeed: Int = 0
    @State private var devSearch: String = ""
    @State private var devStatusFilter: DeviceStatusFilter = .all
    @State private var userSearch: String = ""

    private var isAdmin: Bool { appState.user?.isAdmin == true }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                HStack(spacing: 9) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(MacTheme.accentSoft).frame(width: 30, height: 30)
                        Image(systemName: "waveform.path.ecg").font(.subheadline.weight(.bold)).foregroundStyle(MacTheme.accent)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("节点流量统计").font(.subheadline.weight(.bold))
                        Text("macOS 客户端").font(.caption2).foregroundStyle(MacTheme.textMuted)
                    }
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                List(selection: $appState.selectedPage) {
                    Label("流量概览", systemImage: "chart.bar.fill").tag(MacSidebarItem.traffic)
                    HStack {
                        Label("设备管理", systemImage: "laptopcomputer.and.iphone")
                        Spacer()
                        if let cnt = statsVM.stats?.devices.count {
                            Text("\(cnt)").font(.caption2.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(MacTheme.textMuted)
                                .padding(.horizontal, 6).padding(.vertical, 1.5)
                                .background(Capsule().fill(MacTheme.subtleBackground))
                        }
                    }.tag(MacSidebarItem.devices)
                    if isAdmin {
                        HStack {
                            Label("用户管理", systemImage: "person.2.fill")
                            Spacer()
                            if !adminVM.users.isEmpty {
                                Text("\(adminVM.users.count)").font(.caption2.weight(.semibold)).monospacedDigit()
                                    .foregroundStyle(MacTheme.textMuted)
                                    .padding(.horizontal, 6).padding(.vertical, 1.5)
                                    .background(Capsule().fill(MacTheme.subtleBackground))
                            }
                        }.tag(MacSidebarItem.users)
                    }
                    Label("设置", systemImage: "gearshape.fill").tag(MacSidebarItem.settings)
                }
                .listStyle(.sidebar)

                if let u = appState.user {
                    Divider().overlay(MacTheme.border)
                    HStack(spacing: 9) {
                        ZStack {
                            Circle().fill(MacTheme.accentSoft).frame(width: 28, height: 28)
                            Text(String(u.username.prefix(1)).uppercased()).font(.caption.weight(.bold)).foregroundStyle(MacTheme.accent)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(u.username).font(.caption.weight(.semibold))
                            if let main = statsVM.stats?.mainPool {
                                Text("主力余 \(String(format: "%.1f%%", main.remainingPercentage))")
                                    .font(.caption2).monospacedDigit()
                                    .foregroundStyle(main.usagePercentage >= 95 ? MacTheme.danger : (main.usagePercentage >= 80 ? MacTheme.warning : MacTheme.online))
                            } else {
                                Text(u.roleDisplayName).font(.caption2).foregroundStyle(MacTheme.textMuted)
                            }
                        }
                        Spacer()
                    }
                    .padding(12)
                }
            }
            .navigationSplitViewColumnWidth(min: 204, ideal: 214, max: 240)
        } detail: {
            VStack(spacing: 0) {
                // 顶部工具栏
                HStack(spacing: 12) {
                    Text(pageTitle).font(.title3.weight(.bold)).foregroundStyle(MacTheme.textPrimary)

                    if appState.selectedPage == .traffic {
                        LiveStatusPill()
                    }

                    Spacer()

                    if appState.selectedPage == .traffic && !statsVM.months.isEmpty {
                        Picker("", selection: Binding(
                            get: { statsVM.selectedMonth },
                            set: { m in Task { await statsVM.refresh(month: m); chartAnimateSeed += 1 } }
                        )) {
                            ForEach(Array(statsVM.months.enumerated()), id: \.element) { idx, ym in
                                Text(Formatting.monthLabel(ym, isCurrent: idx == 0)).tag(ym)
                            }
                        }
                        .frame(width: 170)
                    }
                    if appState.selectedPage == .devices && isAdmin {
                        Button("+ 新建设备") {
                            createDeviceOwner = appState.user?.username ?? ""
                            showCreateDevice = true
                        }.buttonStyle(.bordered)
                    }
                    if appState.selectedPage == .users && isAdmin {
                        Button("+ 新建用户") { showCreateUser = true }.buttonStyle(.bordered)
                    }
                    Button {
                        Task {
                            await statsVM.refresh()
                            if isAdmin { await adminVM.refresh() }
                            chartAnimateSeed += 1
                        }
                    } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(statsVM.isLoading)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 14)

                Divider().overlay(MacTheme.border)

                ScrollView {
                    Group {
                        switch appState.selectedPage {
                        case .traffic: trafficPage
                        case .devices: devicesPage
                        case .users: usersPage
                        case .settings: settingsPage
                        }
                    }
                    .padding(22)
                }
            }
            .background(MacTheme.background)
        }
        .onChange(of: statsVM.stats?.updatedAt) { _, _ in
            if let devs = statsVM.stats?.devices {
                appState.pruneDeviceOverrides(validIDs: Set(devs.map(\.deviceID)))
            }
        }
        .sheet(item: $calibratingPool) { pool in
            MacSetPoolSheet(pool: pool, month: statsVM.selectedMonth) { gb in
                try await statsVM.setPoolUsed(server: pool.server, month: statsVM.selectedMonth, usedGB: gb)
                appState.showToast("已校准实际用量")
            }
        }
        .sheet(item: $detailPool) { pool in
            MacPoolDetailSheet(
                pool: pool,
                todayGB: statsVM.stats?.summaries?[pool.server]?.todayGB ?? 0,
                isHistorical: statsVM.isHistoricalMonth,
                isAdmin: isAdmin,
                onCalibrate: {
                    let target = pool
                    detailPool = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        calibratingPool = target
                    }
                }
            )
        }
        .sheet(item: $renamingDevice) { dev in
            MacRenameSheet(
                device: dev,
                currentManualKind: appState.manualDeviceKind(for: dev.deviceID)
            ) { name, chosenKind in
                if name != dev.name {
                    try await statsVM.renameDevice(deviceID: dev.deviceID, name: name)
                }
                appState.setDeviceKind(chosenKind, for: dev.deviceID)
                appState.showToast("设备信息已更新")
            }
        }
        .sheet(item: $assigningDevice) { dev in
            MacAssignSheet(device: dev, owners: adminVM.users.isEmpty ? statsVM.availableOwners : adminVM.users.map(\.username)) { owner in
                try await statsVM.assignDevice(deviceID: dev.deviceID, username: owner)
                appState.showToast("已调整归属至 \(owner)")
            }
        }
        .sheet(isPresented: $showCreateUser) {
            MacCreateUserSheet { u, role in
                try await adminVM.createUser(username: u, role: role)
                appState.showToast("账号已创建")
            }
        }
        .sheet(isPresented: $showCreateDevice) {
            MacCreateDeviceSheet(owners: adminVM.users.isEmpty ? statsVM.availableOwners : adminVM.users.map(\.username), defaultOwner: createDeviceOwner) { owner, name, home, chosenKind in
                let createdID = try await adminVM.createDevice(username: owner, name: name, withHome: home)
                if let chosenKind, let createdID, !createdID.isEmpty {
                    appState.setDeviceKind(chosenKind, for: createdID)
                }
                await statsVM.refresh()
                appState.showToast("设备已创建")
            }
        }
        .sheet(isPresented: $showChangePW) {
            MacChangePasswordView(isForced: false)
                .environmentObject(appState)
                .frame(width: 380, height: 320)
        }
        .confirmationDialog("重置订阅链接", isPresented: Binding(get: { resetSubTarget != nil }, set: { if !$0 { resetSubTarget = nil } }), presenting: resetSubTarget) { dev in
            Button("确认重置并复制新链接", role: .destructive) {
                Task {
                    do { try await statsVM.resetSubscription(deviceID: dev.deviceID); appState.showToast("订阅链接已重置并复制") }
                    catch { appState.showToast(error.localizedDescription, kind: .error) }
                }
            }
            Button("取消", role: .cancel) {}
        } message: { dev in
            Text("确定重置「\(dev.name)」的订阅链接吗？重置后旧配置立即断开连接，必须用新订阅链接重新导入。")
        }
        .confirmationDialog("删除设备", isPresented: Binding(get: { deleteDeviceTarget != nil }, set: { if !$0 { deleteDeviceTarget = nil } }), presenting: deleteDeviceTarget) { dev in
            Button("确认删除", role: .destructive) {
                Task {
                    do { try await statsVM.deleteDevice(deviceID: dev.deviceID); appState.showToast("设备已删除") }
                    catch { appState.showToast(error.localizedDescription, kind: .error) }
                }
            }
            Button("取消", role: .cancel) {}
        } message: { dev in
            Text("确定删除「\(dev.name)」吗？凭证立即失效，历史用量清除，不可恢复。")
        }
        .confirmationDialog((toggleUserTarget?.enabled == true) ? "停用账号" : "启用账号", isPresented: Binding(get: { toggleUserTarget != nil }, set: { if !$0 { toggleUserTarget = nil } }), presenting: toggleUserTarget) { u in
            let next = !u.enabled
            Button(next ? "确认启用" : "确认停用", role: next ? nil : .destructive) {
                Task {
                    do { try await adminVM.setEnabled(username: u.username, enabled: next); appState.showToast(next ? "已启用 \(u.username)" : "已停用 \(u.username)") }
                    catch { appState.showToast(error.localizedDescription, kind: .error) }
                }
            }
            Button("取消", role: .cancel) {}
        } message: { u in
            Text(u.enabled ? "停用「\(u.username)」后其名下设备节点将失效并注销会话。" : "启用「\(u.username)」后恢复登录与未单独停用的设备访问。")
        }
        .confirmationDialog("删除账号", isPresented: Binding(get: { deleteUserTarget != nil }, set: { if !$0 { deleteUserTarget = nil } }), presenting: deleteUserTarget) { u in
            Button("确认删除", role: .destructive) {
                Task {
                    do { try await adminVM.deleteUser(username: u.username); await statsVM.refresh(); appState.showToast("已删除账号 \(u.username)") }
                    catch { appState.showToast(error.localizedDescription, kind: .error) }
                }
            }
            Button("取消", role: .cancel) {}
        } message: { u in
            Text("确定永久删除用户「\(u.username)」及其名下所有设备与历史记录吗？此操作不可恢复。")
        }
    }

    private var pageTitle: String {
        switch appState.selectedPage {
        case .traffic: return "流量概览"
        case .devices: return "设备管理"
        case .users: return "用户管理"
        case .settings: return "设置"
        }
    }

    // MARK: - 1. 流量概览 V2（Hero 主力 + 到期副节点 + 用户占比 + Top 6 柱状图 + 在线胶囊条）
    private var trafficPage: some View {
        VStack(alignment: .leading, spacing: 15) {
            if let stats = statsVM.stats {
                let mainPool = stats.mainPool
                let retiringPools = stats.orderedPools.filter { $0.key != "main" }.map(\.pool)

                // 顶部主次分层：左 Hero 日本主力 / 右 即将到期节点
                HStack(alignment: .top, spacing: 14) {
                    if let mainPool {
                        HeroMainPoolCard(
                            pool: mainPool,
                            todayGB: stats.summaries?["main"]?.todayGB ?? 0,
                            isHistorical: statsVM.isHistoricalMonth,
                            animateSeed: chartAnimateSeed,
                            isAdmin: isAdmin,
                            onCalibrate: { calibratingPool = mainPool }
                        )
                        .frame(maxWidth: .infinity)
                    }

                    if appState.showRetiringNodes && !retiringPools.isEmpty {
                        VStack(spacing: 12) {
                            ForEach(retiringPools) { pool in
                                RetiringPoolCard(
                                    pool: pool,
                                    todayGB: stats.summaries?[pool.server]?.todayGB ?? 0,
                                    isHistorical: statsVM.isHistoricalMonth,
                                    isAdmin: isAdmin,
                                    onOpenDetail: { detailPool = pool },
                                    onCalibrate: { calibratingPool = pool }
                                )
                            }
                        }
                        .frame(width: 300)
                    }
                }

                // 中部双栏分析：左 用户份额排行 / 右 设备本月分布 Top 6 柱状图
                HStack(alignment: .top, spacing: 14) {
                    UserUsageBreakdownCard(
                        devices: stats.devices,
                        officialUsedGB: mainPool?.usedGB ?? 0,
                        isHistorical: statsVM.isHistoricalMonth,
                        onSelectOwner: { owner in
                            statsVM.ownerFilter = owner
                            statsVM.sortOption = .month
                            devStatusFilter = .all
                            appState.selectedPage = .devices
                        }
                    )
                    .frame(maxWidth: .infinity)

                    DeviceDistributionChartCard(
                        devices: stats.devices,
                        selectedPoolKey: $chartPoolKey,
                        selectedBarID: $selectedBarID,
                        showRetiringPools: appState.showRetiringNodes,
                        isHistorical: statsVM.isHistoricalMonth
                    )
                    .frame(maxWidth: .infinity)
                }

                // 底部实时在线设备图标卡片区（历史月份隐藏）
                if !statsVM.isHistoricalMonth {
                    let onlineDevices = stats.devices.filter(\.isEffectivelyOnline)
                        .sorted { $0.mainUsage.todayGB > $1.mainUsage.todayGB }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Text("当前在线 \(stats.summary.onlineDevices) / \(stats.summary.totalDevices) 台")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(MacTheme.textPrimary)
                                .monospacedDigit()

                            HStack(spacing: 10) {
                                ForEach(MacDeviceKind.selectableCases) { kind in
                                    HStack(spacing: 4) {
                                        RoundedRectangle(cornerRadius: 2).fill(kind.tintColor).frame(width: 7, height: 7)
                                        Text(kind.shortLabel).font(.system(size: 10)).foregroundStyle(MacTheme.textMuted)
                                    }
                                }
                            }

                            Spacer(minLength: 8)

                            Text("更新于 \(Formatting.clockTime(stats.updatedAt)) · 官方同步 5 分钟/次")
                                .font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textMuted)

                            Button("查看全部 ›") {
                                statsVM.ownerFilter = "ALL"
                                statsVM.sortOption = .lastSeen
                                devStatusFilter = .online
                                appState.selectedPage = .devices
                            }
                            .buttonStyle(.plain)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MacTheme.accent)
                        }

                        if onlineDevices.isEmpty {
                            Text("暂无在线设备（2 分钟内活跃）")
                                .font(.caption).foregroundStyle(MacTheme.textMuted)
                                .padding(.vertical, 6)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 9) {
                                    ForEach(onlineDevices.prefix(12)) { dev in
                                        let kind = appState.effectiveDeviceKind(for: dev)
                                        Button {
                                            statsVM.ownerFilter = dev.owner.isEmpty ? "ALL" : dev.owner
                                            statsVM.sortOption = .lastSeen
                                            devStatusFilter = .online
                                            appState.selectedPage = .devices
                                        } label: {
                                            HStack(spacing: 9) {
                                                MacDeviceKindBadge(kind: kind, isOnline: true, size: 32)
                                                VStack(alignment: .leading, spacing: 1.5) {
                                                    Text(dev.name).font(.caption.weight(.semibold)).foregroundStyle(MacTheme.textPrimary).lineLimit(1)
                                                    HStack(spacing: 6) {
                                                        Text(dev.owner).foregroundStyle(MacTheme.textMuted)
                                                        Text(String(format: "%.2fG", dev.mainUsage.todayGB)).fontWeight(.semibold).monospacedDigit().foregroundStyle(MacTheme.accent)
                                                    }
                                                    .font(.system(size: 10))
                                                }
                                            }
                                            .padding(.horizontal, 10).padding(.vertical, 8)
                                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MacTheme.subtleBackground))
                                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(MacTheme.border, lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .macCard(padding: 14, radius: 15)
                }

            } else if let err = statsVM.errorMessage {
                VStack(spacing: 10) {
                    Text(err).foregroundStyle(MacTheme.danger)
                    Button("重试") { Task { await statsVM.loadInitial() } }.buttonStyle(.borderedProminent)
                }.frame(maxWidth: .infinity).padding(.vertical, 40)
            } else {
                ProgressView("正在加载流量数据…").frame(maxWidth: .infinity).padding(.vertical, 40)
            }
        }
    }

    // MARK: - 2. 设备管理 V2
    private var devicesPage: some View {
        let allDevs = statsVM.stats?.devices ?? []
        let onlineCount = allDevs.filter(\.isEffectivelyOnline).count
        let sumMain = allDevs.reduce(0.0) { $0 + $1.mainUsage.monthGB }
        let sumToday = allDevs.reduce(0.0) { $0 + $1.mainUsage.todayGB }
        let maxMain = max(0.01, allDevs.map(\.mainUsage.monthGB).max() ?? 0.01)

        let filtered = statsVM.filteredAndSortedDevices.filter { d in
            if devStatusFilter == .online && !d.isEffectivelyOnline { return false }
            if devStatusFilter == .disabled && d.enabled { return false }
            let q = devSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !q.isEmpty && !"\(d.name) \(d.owner)".lowercased().contains(q) { return false }
            return true
        }

        return VStack(alignment: .leading, spacing: 14) {
            // 顶部 4 格 KPI（对齐 iOS v1.1.0 口径）
            HStack(spacing: 12) {
                MiniKPITile(title: "设备总数", value: "\(allDevs.count)", unit: "台", icon: "laptopcomputer.and.iphone", tint: MacTheme.accent)
                MiniKPITile(title: "当前在线", value: "\(onlineCount)", unit: "台活跃", icon: "dot.radiowaves.left.and.right", tint: MacTheme.online)
                MiniKPITile(title: "日本主力本月汇总", value: Formatting.gbNumber(sumMain), unit: "GB", icon: "waveform.path.ecg", tint: MacTheme.accent)
                MiniKPITile(title: "日本主力今日汇总", value: Formatting.gbNumber(sumToday), unit: "GB", icon: "bolt.fill", tint: MacTheme.online)
            }

            // 搜索 + 归属 + 状态分段（保留） + 排序
            HStack(spacing: 8) {
                TextField("搜索设备名或归属…", text: $devSearch)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)

                if isAdmin {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            filterButton("全部用户", "ALL")
                            ForEach(statsVM.availableOwners, id: \.self) { owner in filterButton(owner, owner) }
                        }
                    }
                }

                Spacer()

                Picker("", selection: $devStatusFilter) {
                    ForEach(DeviceStatusFilter.allCases) { f in Text(f.title).tag(f) }
                }
                .pickerStyle(.segmented)
                .frame(width: 175)

                Picker("", selection: $statsVM.sortOption) {
                    ForEach(DeviceSortOption.allCases) { opt in Text(opt.title).tag(opt) }
                }
                .frame(width: 128)
            }

            HStack {
                Text("轻点设备卡片左侧图标或「改名」即可修改设备类型（自动识别 + 本地覆盖）")
                    .font(.caption2).foregroundStyle(MacTheme.textMuted)
                Spacer()
            }

            // 高质感主次分层设备卡片网格
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 13)], spacing: 13) {
                ForEach(filtered) { dev in
                    let kind = appState.effectiveDeviceKind(for: dev)
                    let isManual = appState.manualDeviceKind(for: dev.deviceID) != nil
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .center, spacing: 10) {
                            Button {
                                typePickerDeviceID = dev.deviceID
                            } label: {
                                MacDeviceKindBadge(kind: kind, isOnline: dev.isEffectivelyOnline, size: 38)
                            }
                            .buttonStyle(.plain)
                            .help("点击修改设备类型")
                            .popover(isPresented: Binding(
                                get: { typePickerDeviceID == dev.deviceID },
                                set: { if !$0 && typePickerDeviceID == dev.deviceID { typePickerDeviceID = nil } }
                            )) {
                                MacDeviceTypePickerPopover(
                                    device: dev,
                                    currentManual: appState.manualDeviceKind(for: dev.deviceID)
                                ) { chosen in
                                    appState.setDeviceKind(chosen, for: dev.deviceID)
                                    appState.showToast(chosen.map { "已设为\($0.label)" } ?? "已恢复自动识别")
                                    typePickerDeviceID = nil
                                }
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(dev.name).font(.subheadline.weight(.bold)).foregroundStyle(MacTheme.textPrimary).lineLimit(1)
                                    Text(isManual ? "\(kind.shortLabel)·手动" : kind.shortLabel)
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(kind.tintColor)
                                        .padding(.horizontal, 5).padding(.vertical, 1.5)
                                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(kind.softBackground))
                                }
                                HStack(spacing: 5) {
                                    if isAdmin { Text(dev.owner).foregroundStyle(MacTheme.textSecondary) }
                                    if !dev.withHome { MacBadge(text: "无家宽", fg: MacTheme.warning, bg: MacTheme.warningSoft) }
                                    if !dev.enabled { MacBadge(text: "已停用", fg: MacTheme.danger, bg: MacTheme.dangerSoft) }
                                }
                                .font(.caption2)
                            }

                            Spacer()
                            Text(dev.isEffectivelyOnline ? "在线 · \(Formatting.relativeTime(dev.lastSeen))" : Formatting.relativeTime(dev.lastSeen))
                                .font(.caption2.weight(dev.isEffectivelyOnline ? .semibold : .regular))
                                .foregroundStyle(dev.isEffectivelyOnline ? MacTheme.online : MacTheme.textMuted)
                        }

                        HStack(alignment: .firstTextBaseline) {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(Formatting.gbNumber(dev.mainUsage.monthGB))
                                    .font(.title2.weight(.bold)).monospacedDigit()
                                Text("GB").font(.caption.weight(.semibold)).foregroundStyle(MacTheme.textSecondary)
                                Text("日本主力本月").font(.caption2).foregroundStyle(MacTheme.textMuted)
                            }
                            Spacer()
                            Text("今日 \(Formatting.gb(dev.mainUsage.todayGB)) · ↑\(Formatting.gbNumber(dev.mainUsage.uploadMonthGB)) / ↓\(Formatting.gbNumber(dev.mainUsage.downloadMonthGB))")
                                .font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                        }

                        MacProgressBar(percentage: dev.mainUsage.monthGB > 0 ? max(3, (dev.mainUsage.monthGB / maxMain) * 100) : 0, height: 5.5)

                        if appState.showRetiringNodes {
                            HStack {
                                HStack(spacing: 5) {
                                    MacBadge(text: "到期", fg: MacTheme.textMuted, bg: MacTheme.subtleBackground)
                                    Text("临时 \(Formatting.gb(dev.nightUsage.monthGB)) · 店内 Vultr \(Formatting.gb(dev.vultrUsage.monthGB))")
                                        .font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textSecondary)
                                }
                                Spacer()
                                Text("不与主力相加").font(.caption2).foregroundStyle(MacTheme.textMuted)
                            }
                            .padding(.horizontal, 9).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8).fill(MacTheme.subtleBackground))
                        }

                        Divider().overlay(MacTheme.border)

                        HStack(spacing: 6) {
                            Button("复制订阅") {
                                Task {
                                    do { try await statsVM.copySubscription(deviceID: dev.deviceID); appState.showToast("订阅链接已复制") }
                                    catch { appState.showToast(error.localizedDescription, kind: .error) }
                                }
                            }.buttonStyle(.borderedProminent).controlSize(.small)
                            Button("改名") { renamingDevice = dev }.buttonStyle(.bordered).controlSize(.small)
                            Spacer()
                            if isAdmin {
                                Button("YAML") {
                                    Task {
                                        do { if try await statsVM.saveConfigYAML(device: dev) { appState.showToast("配置已保存") } }
                                        catch { appState.showToast(error.localizedDescription, kind: .error) }
                                    }
                                }.buttonStyle(.bordered).controlSize(.small)
                                Button("归属") { assigningDevice = dev }.buttonStyle(.bordered).controlSize(.small)
                            }
                            Menu("更多") {
                                Button("重置订阅链接", role: .destructive) { resetSubTarget = dev }
                                if isAdmin {
                                    Divider()
                                    Button(dev.enabled ? "停用设备" : "启用设备") {
                                        Task {
                                            do { try await statsVM.setDeviceEnabled(deviceID: dev.deviceID, enabled: !dev.enabled); appState.showToast("已更新设备状态") }
                                            catch { appState.showToast(error.localizedDescription, kind: .error) }
                                        }
                                    }
                                    Button("删除设备", role: .destructive) { deleteDeviceTarget = dev }
                                }
                            }.controlSize(.small)
                        }
                    }
                    .macCard(padding: 15, radius: 15)
                    .opacity(dev.enabled ? 1 : 0.62)
                }
            }
        }
    }

    private func filterButton(_ label: String, _ value: String) -> some View {
        let active = statsVM.ownerFilter == value
        return Button(label) { statsVM.ownerFilter = value }
            .buttonStyle(.plain)
            .font(.caption.weight(active ? .semibold : .medium))
            .foregroundStyle(active ? MacTheme.accent : MacTheme.textSecondary)
            .padding(.horizontal, 10).padding(.vertical, 4.5)
            .background(Capsule().fill(active ? MacTheme.accentSoft : MacTheme.subtleBackground))
    }

    // MARK: - 3. 用户管理 V2
    private var usersPage: some View {
        let allUsers = adminVM.users
        let activeCnt = allUsers.filter(\.enabled).count
        let mustPwCnt = allUsers.filter(\.mustChangePassword).count
        let totalMonth = max(0.01, allUsers.reduce(0.0) { $0 + $1.monthGB })
        let devicesByOwner = Dictionary(grouping: statsVM.stats?.devices ?? [], by: \.owner)

        let list = allUsers.filter { u in
            let q = userSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return q.isEmpty || u.username.lowercased().contains(q)
        }

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                MiniKPITile(title: "账号总数", value: "\(allUsers.count)", unit: "人", icon: "person.2.fill", tint: MacTheme.accent)
                MiniKPITile(title: "正常 / 已停用", value: "\(activeCnt)", unit: "/ \(allUsers.count - activeCnt) 停用", icon: "checkmark.shield.fill", tint: MacTheme.online)
                MiniKPITile(title: "待首次改密", value: "\(mustPwCnt)", unit: "人", icon: "lock.rotation", tint: mustPwCnt > 0 ? MacTheme.warning : MacTheme.textMuted)
            }

            HStack {
                TextField("搜索用户名…", text: $userSearch)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                Spacer()
                Text("停用或删除账号将同步更新节点凭证（需二次确认）")
                    .font(.caption).foregroundStyle(MacTheme.textMuted)
            }

            VStack(spacing: 10) {
                ForEach(list) { u in
                    let isSelf = appState.user?.username == u.username
                    let ownerDevs = devicesByOwner[u.username] ?? []
                    let onlineCnt = ownerDevs.filter(\.isEffectivelyOnline).count
                    let todaySum = ownerDevs.reduce(0.0) { $0 + $1.mainUsage.todayGB }
                    let share = min(100, (u.monthGB / totalMonth) * 100)

                    HStack(spacing: 16) {
                        HStack(spacing: 11) {
                            ZStack {
                                Circle().fill(MacTheme.accentSoft).frame(width: 34, height: 34)
                                Text(String(u.username.prefix(1)).uppercased()).font(.subheadline.weight(.bold)).foregroundStyle(MacTheme.accent)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(u.username).font(.subheadline.weight(.bold))
                                    if isSelf { MacBadge(text: "当前登录") }
                                }
                                HStack(spacing: 5) {
                                    MacBadge(text: u.roleDisplayName, fg: u.isAdmin ? MacTheme.accent : MacTheme.textSecondary, bg: u.isAdmin ? MacTheme.accentSoft : MacTheme.subtleBackground)
                                    MacBadge(text: u.enabled ? "正常" : "已停用", fg: u.enabled ? MacTheme.online : MacTheme.danger, bg: u.enabled ? MacTheme.onlineSoft : MacTheme.dangerSoft)
                                    if u.mustChangePassword { MacBadge(text: "待改密", fg: MacTheme.warning, bg: MacTheme.warningSoft) }
                                }
                            }
                        }
                        .frame(width: 210, alignment: .leading)

                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("日本主力本月 \(Formatting.gb(u.monthGB))").font(.caption.weight(.medium)).monospacedDigit()
                                Spacer()
                                Text("占 \(String(format: "%.1f%%", share)) · 今日 \(Formatting.gb(todaySum))").font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                            }
                            MacProgressBar(percentage: u.monthGB > 0 ? max(3, share) : 0, height: 5.5)
                        }
                        .frame(maxWidth: .infinity)

                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(u.deviceCount) 台设备").font(.subheadline.weight(.bold)).monospacedDigit()
                            Text(onlineCnt > 0 ? "\(onlineCnt) 台在线" : "当前无在线").font(.caption2).foregroundStyle(onlineCnt > 0 ? MacTheme.online : MacTheme.textMuted)
                        }
                        .frame(width: 82, alignment: .trailing)

                        HStack(spacing: 6) {
                            Button("+ 设备") {
                                createDeviceOwner = u.username
                                showCreateDevice = true
                            }.buttonStyle(.borderedProminent).controlSize(.small)
                            Button("重置密码") {
                                Task {
                                    do { try await adminVM.resetPassword(username: u.username); appState.showToast("已重置 \(u.username) 的密码") }
                                    catch { appState.showToast(error.localizedDescription, kind: .error) }
                                }
                            }.buttonStyle(.bordered).controlSize(.small)
                            Button(u.enabled ? "停用" : "启用") {
                                toggleUserTarget = u
                            }.buttonStyle(.bordered).controlSize(.small).disabled(isSelf)
                            Button("删除", role: .destructive) {
                                deleteUserTarget = u
                            }.buttonStyle(.bordered).controlSize(.small).disabled(isSelf)
                        }
                    }
                    .macCard(padding: 14, radius: 14)
                    .opacity(u.enabled ? 1 : 0.62)
                }
            }
        }
    }

    // MARK: - 4. 设置
    private var settingsPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                settingRow("显示即将到期节点", "关闭后隐藏临时节点与店内 Vultr，进入「日本主力专注模式」") {
                    Toggle("", isOn: Binding(get: { appState.showRetiringNodes }, set: { appState.setShowRetiringNodes($0) }))
                        .toggleStyle(.switch).labelsHidden()
                }
                Divider().overlay(MacTheme.border)
                settingRow("菜单栏显示样式", "正常显示绿色剩余%，≥80% 琥珀色，≥95% 红色") {
                    Picker("", selection: Binding(get: { appState.menuBarStyle }, set: { appState.setMenuBarStyle($0) })) {
                        ForEach(MenuBarDisplayStyle.allCases) { s in Text(s.label).tag(s) }
                    }.pickerStyle(.segmented).frame(width: 280)
                }
                Divider().overlay(MacTheme.border)
                settingRow("外观模式", "同时控制主窗口与右上角菜单栏弹出面板") {
                    Picker("", selection: Binding(get: { appState.appearanceMode }, set: { appState.setAppearance($0) })) {
                        ForEach(MacAppearanceMode.allCases) { m in Text(m.label).tag(m) }
                    }.pickerStyle(.segmented).frame(width: 230)
                }
                Divider().overlay(MacTheme.border)
                settingRow("开机自动启动", "登录 macOS 后自动常驻菜单栏（临时签名版可在系统登录项中手动添加）") {
                    HStack(spacing: 10) {
                        Button("登录项设置") {
                            appState.openSystemLoginItemsSettings()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Toggle("", isOn: Binding(get: { appState.launchAtLogin }, set: { appState.setLaunchAtLogin($0) }))
                            .toggleStyle(.switch).labelsHidden()
                    }
                }
                .onAppear {
                    appState.refreshLaunchAtLoginStatus()
                }
            }
            .background(RoundedRectangle(cornerRadius: 14).fill(MacTheme.cardBackground))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(MacTheme.border, lineWidth: 1))

            VStack(spacing: 0) {
                settingRow("服务器地址", "固定 HTTPS 后端，不内置任何密钥") {
                    Text(MacAppConfig.baseURLString).font(.caption).foregroundStyle(MacTheme.textSecondary).textSelection(.enabled)
                }
                Divider().overlay(MacTheme.border)
                settingRow("版本信息", "NodeStats macOS 原生客户端") {
                    Text(MacAppConfig.appVersion).font(.caption).monospacedDigit().foregroundStyle(MacTheme.textSecondary)
                }
                Divider().overlay(MacTheme.border)
                settingRow("账号操作", "当前账号：\(appState.user?.username ?? "-")") {
                    HStack(spacing: 8) {
                        Button("修改密码") { showChangePW = true }.buttonStyle(.bordered).controlSize(.small)
                        Button("退出登录", role: .destructive) { Task { await appState.logout() } }.buttonStyle(.bordered).controlSize(.small)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 14).fill(MacTheme.cardBackground))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(MacTheme.border, lineWidth: 1))
        }
    }

    private func settingRow<Control: View>(_ title: String, _ subtitle: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(MacTheme.textPrimary)
                Text(subtitle).font(.caption).foregroundStyle(MacTheme.textMuted)
            }
            Spacer()
            control()
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
    }
}

// MARK: - 通用 KPI 瓷砖与呼吸胶囊

private struct MiniKPITile: View {
    let title: String
    let value: String
    let unit: String
    let icon: String
    let tint: Color

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.caption).foregroundStyle(MacTheme.textMuted)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value).font(.title2.weight(.bold)).monospacedDigit().foregroundStyle(MacTheme.textPrimary)
                    Text(unit).font(.caption).foregroundStyle(MacTheme.textMuted)
                }
            }
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.14)).frame(width: 34, height: 34)
                Image(systemName: icon).font(.subheadline.weight(.semibold)).foregroundStyle(tint)
            }
        }
        .frame(maxWidth: .infinity)
        .macCard(padding: 14, radius: 14)
    }
}

private struct LiveStatusPill: View {
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().stroke(MacTheme.online.opacity(pulse ? 0 : 0.75), lineWidth: 1.5).frame(width: 7, height: 7).scaleEffect(pulse ? 2.1 : 0.8)
                Circle().fill(MacTheme.online).frame(width: 6.5, height: 6.5)
            }
            Text("实时监控中").font(.caption.weight(.semibold)).foregroundStyle(MacTheme.online)
        }
        .padding(.horizontal, 9).padding(.vertical, 3.5)
        .background(Capsule().fill(MacTheme.onlineSoft))
        .onAppear { withAnimation(.easeOut(duration: 2.0).repeatForever(autoreverses: false)) { pulse = true } }
    }
}

// MARK: - Hero 日本主力大卡（聚光 + 大号环形剩余仪表 + 4 子指标）

private struct HeroMainPoolCard: View {
    let pool: PoolInfo
    let todayGB: Double
    let isHistorical: Bool
    let animateSeed: Int
    let isAdmin: Bool
    let onCalibrate: () -> Void

    @State private var isHovered = false
    @State private var hoverPoint: CGPoint = .init(x: 220, y: 80)
    @State private var animatedRemainPct: Double = 0
    @State private var animatedUsedPct: Double = 0

    private var statusColor: Color {
        if pool.usagePercentage >= 95 { return MacTheme.danger }
        if pool.usagePercentage >= 80 { return MacTheme.warning }
        return MacTheme.online
    }

    private var elapsedDays: Int {
        max(0, 30 - pool.daysLeft)
    }

    private var safePerDay: Double {
        pool.totalGB / 30.0
    }

    private var remainingPerDay: Double {
        pool.remainingGB / Double(max(1, pool.daysLeft))
    }

    private var remainingPerDaySubtext: String {
        pool.daysLeft <= 0 ? "今日重置" : "剩 \(pool.daysLeft) 天均分"
    }

    private var healthText: String {
        if isHistorical { return "历史月份总结，仅供回溯查看" }
        if pool.throttled == true { return "已触及限速状态，请留意" }
        if pool.usagePercentage >= 95 { return "接近配额上限，注意控制消耗" }
        if pool.usagePercentage >= 80 { return "用量偏高，建议留意剩余额度" }
        return String(format: "充裕，远低于日均安全线 (%.1f GB/天)", safePerDay)
    }

    var body: some View {
        let pct = pool.usagePercentage
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(pool.label).font(.headline.weight(.bold)).foregroundStyle(MacTheme.textPrimary)
                        MacBadge(text: "长期主力", fg: MacTheme.accent, bg: MacTheme.accentSoft)
                        if pool.throttled == true {
                            MacBadge(text: "已限速", fg: MacTheme.danger, bg: MacTheme.dangerSoft)
                        }
                    }
                    Text("官方用量 · 5 分钟自动同步 · 唯一续订保留的核心流量池")
                        .font(.caption).foregroundStyle(MacTheme.textMuted)
                }
                Spacer()
                MacBadge(text: "已用 \(Formatting.percent(pct))", fg: statusColor, bg: statusColor.opacity(0.14)).monospacedDigit()
            }

            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Formatting.gbNumber(pool.usedGB))
                            .font(.system(size: 38, weight: .bold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text("GB").font(.subheadline.weight(.semibold)).foregroundStyle(MacTheme.textSecondary)
                        Text("/ \(Formatting.poolTotalGB(pool.totalGB))").font(.subheadline).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                    }
                    HStack(spacing: 4) {
                        Text("额度评估：").font(.caption).foregroundStyle(MacTheme.textSecondary)
                        Text(healthText).font(.caption.weight(.semibold)).foregroundStyle(statusColor)
                    }
                }
                Spacer()
                ZStack {
                    Circle().stroke(MacTheme.subtleBackground, lineWidth: 7.5)
                    Circle().trim(from: 0, to: CGFloat(animatedRemainPct / 100))
                        .stroke(statusColor, style: StrokeStyle(lineWidth: 7.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 1) {
                        Text(String(format: "%.1f%%", pool.remainingPercentage)).font(.system(size: 16, weight: .bold)).monospacedDigit().foregroundStyle(statusColor)
                        Text("剩余可用").font(.system(size: 9)).foregroundStyle(MacTheme.textMuted)
                    }
                }
                .frame(width: 90, height: 90)
            }

            ShimmerProgressBar(percentage: animatedUsedPct, color: pool.usagePercentage >= 80 ? statusColor : MacTheme.accent, height: 7.5)

            if isHistorical {
                HStack(spacing: 9) {
                    metricBox("当月已用", "\(Formatting.gbNumber(pool.usedGB)) G", "归档总额")
                    metricBox("当月剩余", "\(Formatting.gbNumber(pool.remainingGB)) G", "不结转至下月")
                }
            } else {
                HStack(spacing: 9) {
                    metricBox("今日已用", "\(Formatting.gbNumber(todayGB)) G", "实时累计", tint: MacTheme.accent)
                    metricBox("剩余可用", "\(Formatting.gbNumber(pool.remainingGB)) G", "本月剩余额度")
                    if elapsedDays <= 1 {
                        metricBox("周期日均", "今日 \(Formatting.gbNumber(todayGB)) G", "首日采集口径（防失真）")
                    } else {
                        let daily = pool.collectedGB / Double(elapsedDays)
                        metricBox("周期日均", String(format: "%.2f G/天", daily), String(format: "已过 %d 天 · 安全线 %.1fG", elapsedDays, safePerDay))
                    }
                    metricBox("剩余日均可用", String(format: "%.1f G/天", remainingPerDay), remainingPerDaySubtext, tint: statusColor)
                }
            }

            Divider().overlay(MacTheme.border)
            HStack {
                if isHistorical {
                    Text("历史月份（每月 \(pool.resetDay) 日重置）")
                        .font(.caption).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                } else {
                    Text("重置日期：每月 \(pool.resetDay) 日（下次 \(Formatting.resetDateShort(pool.resetDate))）")
                        .font(.caption).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                }
                Spacer()
                if !isHistorical {
                    Text("倒计时 \(pool.daysLeft) 天").font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(MacTheme.textSecondary)
                }
                if isAdmin {
                    Button("校准", action: onCalibrate).buttonStyle(.bordered).controlSize(.mini)
                }
            }
        }
        .padding(18)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 17, style: .continuous).fill(MacTheme.cardBackground)
                if isHovered {
                    RoundedRectangle(cornerRadius: 17, style: .continuous).fill(
                        RadialGradient(
                            colors: [MacTheme.accent.opacity(0.12), .clear],
                            center: UnitPoint(x: max(0, min(1, hoverPoint.x / 540)), y: max(0, min(1, hoverPoint.y / 280))),
                            startRadius: 12, endRadius: 240
                        )
                    )
                }
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(isHovered ? MacTheme.accent.opacity(0.4) : MacTheme.border, lineWidth: 1))
        .onContinuousHover { phase in
            switch phase {
            case .active(let loc): isHovered = true; hoverPoint = loc
            case .ended: isHovered = false
            }
        }
        .onAppear { animateValues() }
        .onChange(of: animateSeed) { _, _ in
            animatedRemainPct = 0; animatedUsedPct = 0
            animateValues()
        }
        .onChange(of: pool.usedGB) { _, _ in animateValues() }
    }

    private func animateValues() {
        withAnimation(.spring(response: 0.72, dampingFraction: 0.85)) {
            animatedRemainPct = pool.remainingPercentage
            animatedUsedPct = pool.usagePercentage
        }
    }

    private func metricBox(_ label: String, _ val: String, _ note: String, tint: Color = MacTheme.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 10)).foregroundStyle(MacTheme.textMuted)
            Text(val).font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.8)
            Text(note).font(.system(size: 9.5)).foregroundStyle(MacTheme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(MacTheme.subtleBackground))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(MacTheme.border, lineWidth: 1))
    }
}

// MARK: - 即将到期副节点卡

private struct RetiringPoolCard: View {
    let pool: PoolInfo
    let todayGB: Double
    let isHistorical: Bool
    let isAdmin: Bool
    let onOpenDetail: () -> Void
    let onCalibrate: () -> Void

    var body: some View {
        let pct = pool.usagePercentage
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(pool.label).font(.caption.weight(.bold)).foregroundStyle(MacTheme.textPrimary).lineLimit(1)
                Spacer()
                MacBadge(text: "到期不再续订", fg: MacTheme.textMuted, bg: MacTheme.subtleBackground)
            }

            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(Formatting.gbNumber(pool.usedGB)).font(.title3.weight(.bold)).monospacedDigit()
                    Text("GB").font(.caption2.weight(.semibold)).foregroundStyle(MacTheme.textSecondary)
                    Text("/ \(Formatting.poolTotalGB(pool.totalGB))").font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                }
                Spacer()
                MacBadge(
                    text: Formatting.percent(pct),
                    fg: MacTheme.barTint(for: pct),
                    bg: pct >= 95 ? MacTheme.dangerSoft : (pct >= 80 ? MacTheme.warningSoft : MacTheme.accentSoft)
                ).monospacedDigit()
            }

            MacProgressBar(percentage: pct, height: 5)

            HStack {
                if let bal = pool.balance {
                    Text("余额 \(Formatting.usd(bal)) · 待扣 \(Formatting.usd(pool.pendingCharges ?? 0))")
                        .font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textSecondary)
                } else {
                    Text(isHistorical ? "剩 \(Formatting.gb(pool.remainingGB))" : "剩 \(Formatting.gb(pool.remainingGB)) · 今日 \(Formatting.gb(todayGB))")
                        .font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                }
                Spacer()
                Text("详情 ›").font(.caption2.weight(.semibold)).foregroundStyle(MacTheme.accent)
                if isAdmin {
                    Button("校准", action: onCalibrate).buttonStyle(.bordered).controlSize(.mini)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onOpenDetail() }
        .macCard(padding: 14, radius: 15)
        .opacity(0.94)
    }
}

// MARK: - 用户本月用量份额卡片

private struct UserUsageBreakdownCard: View {
    let devices: [DeviceItem]
    let officialUsedGB: Double
    let isHistorical: Bool
    let onSelectOwner: (String) -> Void

    private struct Row: Identifiable {
        let id: String
        let name: String
        let monthGB: Double
        let todayGB: Double
        let totalDevices: Int
        let onlineDevices: Int
    }

    private var rows: [Row] {
        let grouped = Dictionary(grouping: devices, by: \.owner)
        return grouped.map { owner, list in
            Row(
                id: owner,
                name: owner,
                monthGB: list.reduce(0) { $0 + $1.mainUsage.monthGB },
                todayGB: list.reduce(0) { $0 + $1.mainUsage.todayGB },
                totalDevices: list.count,
                onlineDevices: list.filter(\.isEffectivelyOnline).count
            )
        }
        .sorted { $0.monthGB > $1.monthGB }
    }

    var body: some View {
        let list = rows
        let sumDevices = list.reduce(0) { $0 + $1.monthGB }
        let total = max(0.01, sumDevices)
        let gap = officialUsedGB - sumDevices

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("用户本月用量（日本主力）").font(.subheadline.weight(.semibold))
                    Text("按设备上报聚合 · 点击用户直达筛选").font(.caption2).foregroundStyle(MacTheme.textMuted)
                }
                Spacer()
                MacBadge(text: "\(list.count) 位用户", fg: MacTheme.accent, bg: MacTheme.accentSoft).monospacedDigit()
            }

            VStack(spacing: 8) {
                ForEach(list) { r in
                    let share = min(100, (r.monthGB / total) * 100)
                    Button {
                        onSelectOwner(r.name)
                    } label: {
                        VStack(spacing: 4.5) {
                            HStack {
                                HStack(spacing: 6) {
                                    Text(r.name).font(.caption.weight(.bold)).foregroundStyle(MacTheme.textPrimary)
                                    Text(isHistorical ? "\(r.totalDevices)台" : "\(r.totalDevices)台 · \(r.onlineDevices)在线")
                                        .font(.caption2).foregroundStyle(MacTheme.textMuted)
                                }
                                Spacer()
                                HStack(spacing: 6) {
                                    Text("\(Formatting.gbNumber(r.monthGB)) G").font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(MacTheme.textPrimary)
                                    if !isHistorical {
                                        Text("今 \(Formatting.gbNumber(r.todayGB))G").font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                                    }
                                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(MacTheme.textMuted)
                                }
                            }
                            MacProgressBar(percentage: r.monthGB > 0 ? max(3, share) : 0, height: 5)
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            if gap > 1.0 && !isHistorical {
                Text(String(format: "说明：设备上报合计 %.2f G，与官方总额差 %.2f G 为基线或未归因流量。", sumDevices, gap))
                    .font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(MacTheme.subtleBackground))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 224, alignment: .topLeading)
        .macCard(padding: 16, radius: 16)
    }
}

// MARK: - 流光进度条

private struct ShimmerProgressBar: View {
    let percentage: Double
    let color: Color
    var height: CGFloat = 6.5
    @State private var sheenOffset: CGFloat = -1.0
    private var clamped: Double { min(100, max(0, percentage)) }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(MacTheme.subtleBackground)
                if clamped > 0 {
                    let barW = max(geo.size.width * clamped / 100, height)
                    Capsule()
                        .fill(LinearGradient(colors: [color.opacity(0.75), color], startPoint: .leading, endPoint: .trailing))
                        .frame(width: barW)
                        .overlay(
                            LinearGradient(colors: [.clear, .white.opacity(0.42), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: max(barW * 0.55, 24))
                                .offset(x: sheenOffset * barW)
                                .mask(Capsule())
                        )
                }
            }
        }
        .frame(height: height)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: false)) { sheenOffset = 1.6 }
        }
    }
}

// MARK: - 真实数据设备分布柱状图

private struct DeviceDistributionChartCard: View {
    let devices: [DeviceItem]
    @Binding var selectedPoolKey: String
    @Binding var selectedBarID: String?
    let showRetiringPools: Bool
    let isHistorical: Bool

    private struct ChartRow: Identifiable {
        let id: String
        let name: String
        let fullName: String
        let owner: String
        let monthGB: Double
        let todayGB: Double
    }

    private var activeKey: String { showRetiringPools ? selectedPoolKey : "main" }

    private var poolColor: Color {
        switch activeKey {
        case "night": return Color(hex: 0x38BDF8)
        case "vultr": return Color(hex: 0xA78BFA)
        default: return MacTheme.accent
        }
    }

    private var topRows: [ChartRow] {
        devices.map { d in
            let usage: ServerUsage
            switch activeKey {
            case "night": usage = d.nightUsage
            case "vultr": usage = d.vultrUsage
            default: usage = d.mainUsage
            }
            return ChartRow(
                id: d.deviceID,
                name: d.name.replacingOccurrences(of: "Windows ", with: "Win "),
                fullName: d.name,
                owner: d.owner,
                monthGB: usage.monthGB,
                todayGB: usage.todayGB
            )
        }
        .sorted { $0.monthGB > $1.monthGB }
        .prefix(6)
        .map { $0 }
    }

    var body: some View {
        let bars = topRows
        let active = bars.first(where: { $0.id == selectedBarID }) ?? bars.first

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("设备本月用量分布（Top 6）").font(.subheadline.weight(.semibold))
                    Text("点柱子查看详情 · 绝不将三池相加").font(.caption2).foregroundStyle(MacTheme.textMuted)
                }
                Spacer()
                if showRetiringPools {
                    Picker("", selection: $selectedPoolKey) {
                        Text("主力").tag("main")
                        Text("临时").tag("night")
                        Text("Vultr").tag("vultr")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                    .onChange(of: selectedPoolKey) { _, _ in selectedBarID = nil }
                }
            }

            if let active, active.monthGB > 0 {
                HStack {
                    Text("\(active.fullName) · \(active.owner)").font(.caption2.weight(.semibold)).foregroundStyle(MacTheme.textPrimary).lineLimit(1)
                    Spacer()
                    Text(isHistorical
                         ? String(format: "本月 %.2f G", active.monthGB)
                         : String(format: "本月 %.2f G / 今日 %.2f G", active.monthGB, active.todayGB))
                        .font(.caption2).monospacedDigit().foregroundStyle(poolColor)
                }
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(MacTheme.subtleBackground))
            }

            if bars.allSatisfy({ $0.monthGB == 0 }) {
                Text("当前节点本月暂无设备流量记录")
                    .font(.caption).foregroundStyle(MacTheme.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 150)
            } else {
                Chart(bars) { row in
                    BarMark(x: .value("设备", row.name), y: .value("本月 GB", row.monthGB))
                        .foregroundStyle(
                            row.id == active?.id
                                ? LinearGradient(colors: [poolColor.opacity(0.75), poolColor], startPoint: .bottom, endPoint: .top)
                                : LinearGradient(colors: [poolColor.opacity(0.32), poolColor.opacity(0.55)], startPoint: .bottom, endPoint: .top)
                        )
                        .cornerRadius(6)
                        .annotation(position: .top) {
                            if row.monthGB > 0 {
                                Text(String(format: "%.2fG", row.monthGB))
                                    .font(.system(size: 9.5, weight: .semibold)).monospacedDigit()
                                    .foregroundStyle(row.id == active?.id ? poolColor : MacTheme.textSecondary)
                            }
                        }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { val in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.7, dash: [3, 4])).foregroundStyle(MacTheme.border)
                        AxisValueLabel {
                            if let d = val.as(Double.self) {
                                Text(String(format: "%.1fG", d)).font(.caption2).monospacedDigit().foregroundStyle(MacTheme.textMuted)
                            }
                        }
                    }
                }
                .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.caption2).foregroundStyle(MacTheme.textSecondary) } }
                .chartOverlay { proxy in
                    GeometryReader { _ in
                        Rectangle().fill(.clear).contentShape(Rectangle())
                            .onTapGesture { loc in
                                if let name: String = proxy.value(atX: loc.x),
                                   let hit = bars.first(where: { $0.name == name }) {
                                    selectedBarID = hit.id
                                }
                            }
                    }
                }
                .frame(height: 150)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: activeKey)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 224, alignment: .topLeading)
        .macCard(padding: 16, radius: 16)
    }
}

// MARK: - 设备类型图标徽章 & 选择器

extension MacDeviceKind {
    var tintColor: Color {
        switch self {
        case .iphone: return Color(hex: 0x38BDF8)
        case .android: return Color(hex: 0x22C55E)
        case .mac: return Color(hex: 0xA78BFA)
        case .windows: return Color(hex: 0x60A5FA)
        case .other: return Color(hex: 0x94A3B8)
        }
    }

    var softBackground: Color { tintColor.opacity(0.16) }
}

private struct MacDeviceKindBadge: View {
    let kind: MacDeviceKind
    let isOnline: Bool
    var size: CGFloat = 36

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(kind.softBackground)
                .frame(width: size, height: size)
                .overlay(
                    Image(systemName: kind.symbolName)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundStyle(kind.tintColor)
                )

            Circle()
                .fill(isOnline ? MacTheme.online : MacTheme.offline)
                .frame(width: 9, height: 9)
                .overlay(Circle().stroke(MacTheme.cardBackground, lineWidth: 1.8))
                .offset(x: 2, y: 2)
        }
    }
}

private struct MacDeviceTypePickerPopover: View {
    let device: DeviceItem
    let currentManual: MacDeviceKind?
    let onSelect: (MacDeviceKind?) -> Void

    private var autoKind: MacDeviceKind { MacDeviceKind.infer(from: device.name) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("设置设备类型 · \(device.name)").font(.caption.weight(.bold))
            Text("绑定 device_id（改名不丢类型），仅保存本机")
                .font(.caption2).foregroundStyle(MacTheme.textMuted)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(MacDeviceKind.selectableCases) { kind in
                    let active = (currentManual == kind) || (currentManual == nil && autoKind == kind)
                    Button {
                        onSelect(kind)
                    } label: {
                        HStack(spacing: 7) {
                            MacDeviceKindBadge(kind: kind, isOnline: true, size: 26)
                            Text(kind.label).font(.caption.weight(.semibold))
                            Spacer()
                        }
                        .padding(7)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(active ? MacTheme.accentSoft : MacTheme.subtleBackground))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(active ? MacTheme.accent : MacTheme.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            Button("恢复自动识别（当前：\(autoKind.label)）") {
                onSelect(nil)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .frame(maxWidth: .infinity)
        }
        .padding(14)
        .frame(width: 290)
    }
}

private struct MacPoolDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let pool: PoolInfo
    let todayGB: Double
    let isHistorical: Bool
    let isAdmin: Bool
    let onCalibrate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(pool.label).font(.headline.weight(.bold))
                Spacer()
                MacBadge(text: pool.server == "main" ? "长期主力" : "到期不再续订", fg: MacTheme.textSecondary, bg: MacTheme.subtleBackground)
            }

            Divider().overlay(MacTheme.border)

            detailRow("当前已用", "\(Formatting.gbNumber(pool.usedGB)) G / \(Formatting.poolTotalGB(pool.totalGB))")
            if !isHistorical { detailRow("今日增量", Formatting.gb(todayGB)) }
            detailRow("数据来源", pool.isOfficial ? "官方用量 · 5 分钟同步" : "设备采集量")
            detailRow("重置日期", "每月 \(pool.resetDay) 日（剩 \(pool.daysLeft) 天）")
            if let bal = pool.balance { detailRow("账户余额", Formatting.usd(bal)) }
            if let pending = pool.pendingCharges { detailRow("待扣费用", Formatting.usd(pending)) }
            if pool.baselineGB > 0.01 {
                detailRow("历史基线", Formatting.gb(pool.baselineGB))
                detailRow("采集累计", Formatting.gb(pool.collectedGB))
            }

            HStack {
                if isAdmin {
                    Button("校准实际用量") { onCalibrate() }.buttonStyle(.bordered)
                }
                Spacer()
                Button("完成") { dismiss() }.buttonStyle(.borderedProminent)
            }
            .padding(.top, 6)
        }
        .padding(20)
        .frame(width: 360)
    }

    private func detailRow(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.caption).foregroundStyle(MacTheme.textSecondary)
            Spacer()
            Text(v).font(.caption.weight(.semibold)).monospacedDigit()
        }
    }
}

// MARK: - 弹窗 Sheets

private struct MacSetPoolSheet: View {
    @Environment(\.dismiss) private var dismiss
    let pool: PoolInfo; let month: String; let onSave: (Double) async throws -> Void
    @State private var text: String; @State private var err: String?
    init(pool: PoolInfo, month: String, onSave: @escaping (Double) async throws -> Void) {
        self.pool = pool; self.month = month; self.onSave = onSave
        _text = State(initialValue: String(format: "%.2f", pool.usedGB))
    }
    var body: some View {
        VStack(spacing: 14) {
            Text("校准实际用量（\(pool.label)）").font(.headline)
            TextField("已用 GB", text: $text).textFieldStyle(.roundedBorder)
            if let err { Text(err).font(.caption).foregroundStyle(MacTheme.danger) }
            HStack {
                Button("取消") { dismiss() }
                Button("保存") {
                    guard let v = Double(text), v >= 0, v <= 100_000 else { err = "请输入合法数字"; return }
                    Task { do { try await onSave(v); dismiss() } catch { err = error.localizedDescription } }
                }.buttonStyle(.borderedProminent)
            }
        }.padding(22).frame(width: 340)
    }
}

private struct MacRenameSheet: View {
    @Environment(\.dismiss) private var dismiss
    let device: DeviceItem
    let currentManualKind: MacDeviceKind?
    let onSave: (String, MacDeviceKind?) async throws -> Void

    @State private var name: String
    @State private var selectedKind: MacDeviceKind?
    @State private var err: String?

    init(device: DeviceItem, currentManualKind: MacDeviceKind?, onSave: @escaping (String, MacDeviceKind?) async throws -> Void) {
        self.device = device
        self.currentManualKind = currentManualKind
        self.onSave = onSave
        _name = State(initialValue: device.name)
        _selectedKind = State(initialValue: currentManualKind)
    }

    private var autoKind: MacDeviceKind { MacDeviceKind.infer(from: name) }

    var body: some View {
        VStack(spacing: 14) {
            Text("修改设备信息").font(.headline)
            TextField("新名称（≤40 字）", text: $name).textFieldStyle(.roundedBorder)

            VStack(alignment: .leading, spacing: 6) {
                Text("设备类型（可选，绑定 device_id）：").font(.caption2).foregroundStyle(MacTheme.textMuted)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(MacDeviceKind.selectableCases) { kind in
                        let active = (selectedKind == kind) || (selectedKind == nil && autoKind == kind)
                        Button {
                            selectedKind = kind
                        } label: {
                            HStack(spacing: 6) {
                                MacDeviceKindBadge(kind: kind, isOnline: true, size: 24)
                                Text(kind.label).font(.caption.weight(.semibold))
                                Spacer()
                            }
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 8).fill(active ? MacTheme.accentSoft : MacTheme.subtleBackground))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(active ? MacTheme.accent : MacTheme.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if selectedKind != nil {
                    Button("恢复自动识别（当前：\(autoKind.label)）") { selectedKind = nil }
                        .buttonStyle(.plain).font(.caption2).foregroundStyle(MacTheme.accent)
                }
            }

            if let err { Text(err).font(.caption).foregroundStyle(MacTheme.danger) }
            HStack {
                Button("取消") { dismiss() }
                Button("保存") {
                    let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty, t.count <= 40 else { err = "名称不能为空且 ≤40 字"; return }
                    Task { do { try await onSave(t, selectedKind); dismiss() } catch { err = error.localizedDescription } }
                }.buttonStyle(.borderedProminent)
            }
        }.padding(22).frame(width: 350)
    }
}

private struct MacAssignSheet: View {
    @Environment(\.dismiss) private var dismiss
    let device: DeviceItem; let owners: [String]; let onSave: (String) async throws -> Void
    @State private var owner: String; @State private var err: String?
    init(device: DeviceItem, owners: [String], onSave: @escaping (String) async throws -> Void) {
        self.device = device; self.owners = owners; self.onSave = onSave
        _owner = State(initialValue: device.owner)
    }
    var body: some View {
        VStack(spacing: 14) {
            Text("调整设备归属（\(device.name)）").font(.headline)
            Picker("归属用户", selection: $owner) { ForEach(owners, id: \.self) { Text($0).tag($0) } }
            if let err { Text(err).font(.caption).foregroundStyle(MacTheme.danger) }
            HStack {
                Button("取消") { dismiss() }
                Button("确认") { Task { do { try await onSave(owner); dismiss() } catch { err = error.localizedDescription } } }.buttonStyle(.borderedProminent)
            }
        }.padding(22).frame(width: 320)
    }
}

private struct MacCreateUserSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (String, String) async throws -> Void
    @State private var username = ""; @State private var role = "user"; @State private var err: String?
    var body: some View {
        VStack(spacing: 14) {
            Text("新建账号").font(.headline)
            TextField("用户名", text: $username).textFieldStyle(.roundedBorder)
            Picker("角色", selection: $role) { Text("普通用户").tag("user"); Text("管理员").tag("admin") }
            if let err { Text(err).font(.caption).foregroundStyle(MacTheme.danger) }
            HStack {
                Button("取消") { dismiss() }
                Button("创建") {
                    let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !u.isEmpty else { err = "请输入用户名"; return }
                    Task { do { try await onSave(u, role); dismiss() } catch { err = error.localizedDescription } }
                }.buttonStyle(.borderedProminent)
            }
        }.padding(22).frame(width: 320)
    }
}

private struct MacCreateDeviceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let owners: [String]
    let onSave: (String, String, Bool, MacDeviceKind?) async throws -> Void

    @State private var owner: String
    @State private var name = ""
    @State private var withHome = true
    @State private var manualKind: MacDeviceKind?
    @State private var err: String?

    init(owners: [String], defaultOwner: String, onSave: @escaping (String, String, Bool, MacDeviceKind?) async throws -> Void) {
        self.owners = owners; self.onSave = onSave
        _owner = State(initialValue: owners.contains(defaultOwner) ? defaultOwner : (owners.first ?? defaultOwner))
    }

    private var autoKind: MacDeviceKind { MacDeviceKind.infer(from: name) }

    var body: some View {
        VStack(spacing: 14) {
            Text("新建设备").font(.headline)
            Picker("归属用户", selection: $owner) { ForEach(owners, id: \.self) { Text($0).tag($0) } }
            TextField("设备名称（例如：iPhone 18 Pro）", text: $name).textFieldStyle(.roundedBorder)
            Toggle("含家宽备胎节点", isOn: $withHome)

            VStack(alignment: .leading, spacing: 6) {
                Text("设备类型（默认随名称自动识别）：").font(.caption2).foregroundStyle(MacTheme.textMuted)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(MacDeviceKind.selectableCases) { kind in
                        let active = (manualKind == kind) || (manualKind == nil && autoKind == kind)
                        Button {
                            manualKind = kind
                        } label: {
                            HStack(spacing: 6) {
                                MacDeviceKindBadge(kind: kind, isOnline: true, size: 24)
                                Text(kind.label).font(.caption.weight(.semibold))
                                Spacer()
                            }
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 8).fill(active ? MacTheme.accentSoft : MacTheme.subtleBackground))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(active ? MacTheme.accent : MacTheme.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let err { Text(err).font(.caption).foregroundStyle(MacTheme.danger) }
            HStack {
                Button("取消") { dismiss() }
                Button("创建") {
                    let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !owner.isEmpty, !n.isEmpty, n.count <= 40 else { err = "请填写有效归属与设备名"; return }
                    Task { do { try await onSave(owner, n, withHome, manualKind); dismiss() } catch { err = error.localizedDescription } }
                }.buttonStyle(.borderedProminent)
            }
        }.padding(22).frame(width: 360)
    }
}
