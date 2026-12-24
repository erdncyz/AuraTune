import Foundation
import Combine

@MainActor
final class AuthViewModel: ObservableObject {
    enum Mode {
        case login
        case register
    }

    @Published var mode: Mode = .login
    @Published var displayName: String = ""
    @Published var email: String = ""
    @Published var password: String = ""
    @Published var confirmPassword: String = ""
    @Published var isLoading: Bool = false
    @Published private var errorKey: String?
    @Published private var infoKey: String?

    /// Worded when they are shown, so they follow the app language.
    var errorMessage: String? { errorKey.map(localized) }
    var infoMessage: String? { infoKey.map(localized) }

    var canSubmit: Bool {
        let hasCredentials = !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !password.isEmpty

        switch mode {
        case .login:
            return hasCredentials
        case .register:
            return hasCredentials
                && !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && password.count >= 6
                && password == confirmPassword
        }
    }

    func clearMessages() {
        errorKey = nil
        infoKey = nil
    }

    func submit() async {
        clearMessages()

        guard canSubmit else {
            errorKey = "auth.error.invalidInput"
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            switch mode {
            case .login:
                try await FirebaseManager.shared.login(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            case .register:
                try await FirebaseManager.shared.register(
                    email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                    password: password,
                    displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            }
            clearSecrets()
        } catch {
            errorKey = Self.messageKey(for: error)
        }
    }

    func sendPasswordReset() async {
        clearMessages()

        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanEmail.isEmpty else {
            errorKey = "auth.error.resetEmailRequired"
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            try await FirebaseManager.shared.sendPasswordReset(email: cleanEmail)
            infoKey = "auth.info.resetSent"
        } catch {
            errorKey = Self.messageKey(for: error)
        }
    }

    private func clearSecrets() {
        password = ""
        confirmPassword = ""
    }

    private func localized(_ key: String) -> String {
        LanguageManager.shared.localized(key)
    }

    /// The app's own wording for what Firebase reports, which is always in English.
    static func messageKey(for error: Error) -> String {
        switch error as? FirebaseManagerError {
        case .offline: return "auth.error.network"
        case .unauthenticated: return "auth.error.reauthRequired"
        case nil: break
        }

        let authError = error as NSError
        if isSimulatorKeychainError(authError) {
            return "auth.error.simulatorKeychain"
        }

        switch authError.code {
        case 17004:
            // Newer projects do not say whether the e-mail or the password was wrong.
            return "auth.error.invalidCredential"
        case 17005:
            return "auth.error.userDisabled"
        case 17010:
            return "auth.error.tooManyRequests"
        case 17008:
            return "auth.error.invalidEmail"
        case 17009:
            return "auth.error.wrongPassword"
        case 17011:
            return "auth.error.userNotFound"
        case 17007:
            return "auth.error.emailInUse"
        case 17026:
            return "auth.error.weakPassword"
        case 17020:
            return "auth.error.network"
        case 17014:
            return "auth.error.reauthRequired"
        default:
            return "auth.error.unexpected"
        }
    }

    private static func isSimulatorKeychainError(_ error: NSError) -> Bool {
        if error.domain == NSOSStatusErrorDomain && error.code == -34018 {
            return true
        }

        if error.localizedDescription.localizedCaseInsensitiveContains("keychain") {
            return true
        }

        if let failureReason = error.userInfo[NSLocalizedFailureReasonErrorKey] as? String,
           failureReason.localizedCaseInsensitiveContains("keychain") {
            return true
        }

        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            return isSimulatorKeychainError(underlying)
        }

        return false
    }

}
