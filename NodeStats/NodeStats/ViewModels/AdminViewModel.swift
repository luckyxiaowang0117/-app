import Foundation

@MainActor
final class AdminViewModel: ObservableObject {
    @Published var users: [AdminUserItem] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    func refresh() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            users = try await APIClient.shared.fetchAdminUsers()
        } catch is CancellationError {
            // 忽略任务取消
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createUser(username: String, role: String) async throws {
        try await APIClient.shared.createUser(username: username, role: role)
        await refresh()
    }

    func resetPassword(username: String) async throws {
        try await APIClient.shared.resetUserPassword(username: username)
        await refresh()
    }

    func setEnabled(username: String, enabled: Bool) async throws {
        try await APIClient.shared.setUserEnabled(username: username, enabled: enabled)
        await refresh()
    }

    func deleteUser(username: String) async throws {
        try await APIClient.shared.deleteUser(username: username)
        await refresh()
    }

    func createDevice(username: String, name: String, withHome: Bool) async throws -> String? {
        let deviceID = try await APIClient.shared.createDevice(username: username, name: name, withHome: withHome)
        await refresh()
        return deviceID
    }
}
