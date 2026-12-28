import Foundation

@MainActor
final class ChangePasswordViewModel: ObservableObject {
    @Published var oldPassword: String = ""
    @Published var newPassword: String = ""
    @Published var confirmPassword: String = ""
    @Published var isSubmitting: Bool = false
    @Published var errorMessage: String?

    func submit() async -> Bool {
        guard !oldPassword.isEmpty, !newPassword.isEmpty, !confirmPassword.isEmpty else {
            errorMessage = "请完整填写所有密码项"
            return false
        }
        guard newPassword.count >= 8 else {
            errorMessage = "新密码长度不能少于 8 位"
            return false
        }
        guard newPassword == confirmPassword else {
            errorMessage = "两次输入的新密码不一致"
            return false
        }
        guard newPassword != oldPassword else {
            errorMessage = "新密码不能与原密码相同"
            return false
        }
        guard !isSubmitting else { return false }

        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            try await APIClient.shared.changePassword(oldPassword: oldPassword, newPassword: newPassword)
            oldPassword = ""
            newPassword = ""
            confirmPassword = ""
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
