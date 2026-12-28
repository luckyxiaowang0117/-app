import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var statsVM = StatsViewModel()
    @StateObject private var adminVM = AdminViewModel()

    private var isAdmin: Bool {
        appState.user?.isAdmin == true
    }

    var body: some View {
        TabView(selection: $appState.selectedTab) {
            TrafficOverviewView(statsVM: statsVM)
                .tabItem {
                    Label("流量", systemImage: "chart.bar.fill")
                }
                .tag(MainTab.traffic)

            DevicesView(statsVM: statsVM, adminVM: adminVM)
                .tabItem {
                    Label("设备", systemImage: "laptopcomputer.and.iphone")
                }
                .tag(MainTab.devices)

            if isAdmin {
                AdminUsersView(adminVM: adminVM, statsVM: statsVM)
                    .tabItem {
                        Label("管理", systemImage: "person.2.fill")
                    }
                    .tag(MainTab.admin)
            }

            SettingsView()
                .tabItem {
                    Label("设置", systemImage: "gearshape.fill")
                }
                .tag(MainTab.settings)
        }
        .task {
            if statsVM.stats == nil {
                await statsVM.loadInitial()
            }
            if isAdmin && adminVM.users.isEmpty {
                await adminVM.refresh()
            }
        }
        .task(id: "\(appState.refreshInterval.rawValue)-\(scenePhase == .active)") {
            guard scenePhase == .active else { return }
            let intervalSeconds = UInt64(appState.refreshInterval.rawValue * 60)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: intervalSeconds * 1_000_000_000)
                guard !Task.isCancelled, scenePhase == .active else { break }
                if !statsVM.isLoading && !statsVM.isHistoricalMonth {
                    await statsVM.refresh()
                }
            }
        }
    }
}
