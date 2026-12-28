import SwiftUI

@main
struct NodeStatsApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(appState)
                .preferredColorScheme(appState.preferredColorScheme)
                .tint(AppTheme.accent)
        }
    }
}

struct RootContainerView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ZStack(alignment: .bottom) {
            AppTheme.background
                .ignoresSafeArea()

            switch appState.route {
            case .booting:
                VStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(AppTheme.accentSoft)
                            .frame(width: 56, height: 56)
                        Image(systemName: "waveform.path.ecg")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(AppTheme.accent)
                    }

                    Text("节点流量统计")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(AppTheme.textPrimary)

                    HStack(spacing: 8) {
                        ProgressView()
                            .tint(AppTheme.accent)
                        Text("正在验证登录状态…")
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task {
                    await appState.bootstrap()
                }

            case .bootError(let message):
                VStack(spacing: 18) {
                    ErrorStateCard(message: message, retryTitle: "重新连接") {
                        Task { await appState.bootstrap() }
                    }
                    Button("前往登录页") {
                        appState.route = .login
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
                }
                .padding(24)

            case .login:
                LoginView()
                    .transition(.opacity)

            case .forceChangePassword:
                ChangePasswordView(isForced: true)
                    .transition(.opacity)

            case .main:
                MainTabView()
                    .transition(.opacity)
            }

            if let toast = appState.toast {
                ToastView(toast: toast)
                    .padding(.bottom, appState.route == .main ? 68 : 28)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(100)
            }
        }
        .animation(.easeOut(duration: 0.2), value: appState.route)
    }
}
