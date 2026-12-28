import Foundation

@MainActor
final class LoginViewModel: ObservableObject {
    @Published var username: String
    @Published var password: String = ""
    @Published var rememberUsername: Bool = true
    @Published var isSubmitting: Bool = false
    @Published var errorMessage: String?
    @Published var lockedUntil: Date?
    @Published var remainingSeconds: TimeInterval = 0

    private var timerTask: Task<Void, Never>?

    init() {
        let saved = UserDefaults.standard.string(forKey: AppConfig.rememberUsernameKey) ?? ""
        self.username = saved
        self.rememberUsername = !saved.isEmpty || true
    }

    var isLocked: Bool {
        guard let lockedUntil else { return false }
        return lockedUntil > Date()
    }

    var lockDisplayMessage: String {
        guard isLocked else { return "" }
        let mins = max(1, Int(ceil(remainingSeconds / 60)))
        return "账号已锁定，约 \(mins) 分钟后重试（\(Formatting.countdown(remainingSeconds: remainingSeconds))）"
    }

    func submit() async -> UserSession? {
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUser.isEmpty, !password.isEmpty else {
            errorMessage = "请输入用户名和密码"
            return nil
        }
        guard !isSubmitting, !isLocked else { return nil }

        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            let session = try await APIClient.shared.login(username: trimmedUser, password: password)
            if rememberUsername {
                UserDefaults.standard.set(trimmedUser, forKey: AppConfig.rememberUsernameKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AppConfig.rememberUsernameKey)
            }
            stopTimer()
            lockedUntil = nil
            password = ""
            return session
        } catch APIError.locked(let msg, let until) {
            if let until, until > Date() {
                startLockTimer(until: until)
                errorMessage = nil
            } else {
                errorMessage = msg
            }
            return nil
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    private func startLockTimer(until: Date) {
        stopTimer()
        lockedUntil = until
        remainingSeconds = max(0, until.timeIntervalSinceNow)
        timerTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                let remain = until.timeIntervalSinceNow
                if remain <= 0 {
                    self.lockedUntil = nil
                    self.remainingSeconds = 0
                    self.errorMessage = nil
                    break
                }
                self.remainingSeconds = remain
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    func stopTimer() {
        timerTask?.cancel()
        timerTask = nil
    }

    deinit {
        timerTask?.cancel()
    }
}
