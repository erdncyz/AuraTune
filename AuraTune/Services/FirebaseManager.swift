import Foundation
import SwiftUI
import Combine
import FirebaseAuth
import FirebaseFirestore
import GoogleSignIn

extension Notification.Name {
    static let firebaseAuthUserDidChange = Notification.Name("firebaseAuthUserDidChange")
}

enum FirebaseManagerError: LocalizedError {
    case unauthenticated
    case offline

    var errorDescription: String? {
        switch self {
        case .unauthenticated:
            return "The authentication session is unavailable."
        case .offline:
            return "The server could not be reached."
        }
    }
}

/// Firebase Manager to handle auth and Firestore database interactions
class FirebaseManager: ObservableObject {
    static let shared = FirebaseManager()
    
    /// What is known about the signed-in account's profile while `userProfile` is nil.
    enum ProfileLookup {
        case loading
        /// The server has no profile for this account, so it still has to be set up.
        case missing
        /// The profile could not be read, but it may well exist.
        case failed
    }

    @Published var currentUser: FirebaseAuth.User?
    @Published var userProfile: Profile?
    @Published private(set) var profileLookup: ProfileLookup = .loading
    @Published var isInitialized: Bool = false
    
    private let db = Firestore.firestore()
    private var authListener: AuthStateDidChangeListenerHandle?
    /// The name typed at registration. Setup opens as soon as the account
    /// exists, which is before Auth has stored this name.
    private var registeredName: String?
    
    private init() {}
    
    deinit {
        if let listener = authListener {
            Auth.auth().removeStateDidChangeListener(listener)
        }
    }
    
    /// Auth and DB Initialization
    func initialize() async {
        // Set up auth state listener
        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                if self?.currentUser?.uid != user?.uid {
                    self?.profileLookup = .loading
                }
                self?.currentUser = user
                NotificationCenter.default.post(
                    name: .firebaseAuthUserDidChange,
                    object: nil,
                    userInfo: ["userID": user?.uid as Any]
                )
                if let user, !user.isAnonymous {
                    await self?.fetchProfile()
                } else {
                    self?.userProfile = nil
                }
            }
        }
        
        // If we have an authenticated user from previous session, continue.
        if let user = Auth.auth().currentUser, !user.isAnonymous {
            self.currentUser = user
            await fetchProfile()
        } else {
            self.currentUser = nil
            self.userProfile = nil
        }
        
        DispatchQueue.main.async {
            self.isInitialized = true
        }
    }

    func register(email: String, password: String, displayName: String?) async throws {
        registeredName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = try await Auth.auth().createUser(withEmail: email, password: password)
        if let displayName, !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try await updateAuthDisplayName(displayName)
        }
        DispatchQueue.main.async {
            self.currentUser = result.user
        }
        await fetchProfile()
    }

    func login(email: String, password: String) async throws {
        registeredName = nil
        let result = try await Auth.auth().signIn(withEmail: email, password: password)
        DispatchQueue.main.async {
            self.currentUser = result.user
        }
        await fetchProfile()
    }

    /// Signs in with Apple or Google, creating the account the first time.
    func signIn(with provider: SocialProvider) async throws {
        let social = try await SocialSignIn.credential(from: provider)
        // Set first: setup opens as soon as the account exists.
        registeredName = social.name
        let result = try await Auth.auth().signIn(with: social.credential)
        currentUser = result.user
        await fetchProfile()
    }

    /// How the signed-in account proves itself again. Nil means with its password.
    var socialProvider: SocialProvider? {
        let linked = Set((currentUser?.providerData ?? []).map(\.providerID))
        return [SocialProvider.apple, .google].first { linked.contains($0.rawValue) }
    }

    func signOut() throws {
        do {
            NotificationManager.shared.cancelDailyMusicNotification(
                forUserID: currentUser?.uid
            )
            let leaving = Auth.auth().currentUser
            try Auth.auth().signOut()
            GIDSignIn.sharedInstance.signOut()
            if let leaving { PushService.shared.signOut(leaving) }
            DispatchQueue.main.async {
                self.currentUser = nil
                self.userProfile = nil
                self.profileLookup = .loading
                NotificationCenter.default.post(
                    name: .firebaseAuthUserDidChange,
                    object: nil,
                    userInfo: ["userID": NSNull()]
                )
            }
        } catch {
            throw error
        }
    }

    func sendPasswordReset(email: String) async throws {
        // The e-mail and its page follow the app's language, not the phone's.
        Auth.auth().languageCode = LanguageManager.shared.currentLanguage
        try await Auth.auth().sendPasswordReset(withEmail: email)
    }

    func updateAuthDisplayName(_ name: String) async throws {
        guard let user = Auth.auth().currentUser else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }

        let request = user.createProfileChangeRequest()
        request.displayName = trimmedName
        try await request.commitChanges()
    }

    func suggestedOnboardingName() -> String? {
        if let profileName = userProfile?.name.trimmingCharacters(in: .whitespacesAndNewlines), !profileName.isEmpty {
            return profileName
        }

        if let registeredName, !registeredName.isEmpty {
            return registeredName
        }

        if let displayName = currentUser?.displayName?.trimmingCharacters(in: .whitespacesAndNewlines), !displayName.isEmpty {
            return displayName
        }

        // Apple's relay addresses are random letters, not a name.
        if let email = currentUser?.email, !email.hasSuffix("@privaterelay.appleid.com"),
           let localPart = email.split(separator: "@").first {
            let cleaned = localPart.replacingOccurrences(of: ".", with: " ")
                .replacingOccurrences(of: "_", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty {
                return cleaned.capitalized
            }
        }

        return nil
    }

    /// Firebase only deletes an account within minutes of a sign-in, so the account is
    /// confirmed first: with Apple or Google when it uses one of them, otherwise with its
    /// password. A refusal then comes before anything is gone.
    func deleteCurrentAccount(password: String?) async throws {
        guard let user = Auth.auth().currentUser else {
            throw FirebaseManagerError.unauthenticated
        }
        let provider = socialProvider
        var appleCode: String?
        let credential: AuthCredential
        if let provider {
            let social = try await SocialSignIn.credential(from: provider, emailHint: user.email)
            credential = social.credential
            appleCode = social.appleAuthorizationCode
        } else if let email = user.email, let password {
            credential = EmailAuthProvider.credential(withEmail: email, password: password)
        } else {
            throw FirebaseManagerError.unauthenticated
        }
        let userId = user.uid
        let profile = userProfile
        let document = db.collection("profiles").document(userId)

        try await user.reauthenticate(with: credential)
        do {
            try await SocialManager.shared.deleteEverything(of: user)
            try await RemindersManager.shared.deleteCloudState(for: userId)
            try await document.delete()
            if let appleCode {
                // Ends the app's access in the person's Apple Account. The account is
                // deleted either way, so a failure here must not stop it.
                do {
                    try await Auth.auth().revokeToken(withAuthorizationCode: appleCode)
                } catch {
                    print("Apple token could not be revoked: \(error)")
                }
            }
            do {
                try await user.delete()
            } catch {
                // The account stays, so its profile has to stay too. Not awaited: offline it is queued.
                if let profile {
                    try? document.setData(from: profile, merge: true)
                }
                throw error
            }
        } catch {
            RemindersManager.shared.resumeCloudSync()
            throw error
        }

        if provider == .google { try? await GIDSignIn.sharedInstance.disconnect() }
        NotificationManager.shared.cancelDailyMusicNotification(forUserID: userId)
        RemindersManager.shared.removeLocalData(of: userId)
        // Likes, history and the day's songs: what is kept per account ends with its id.
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasSuffix(".\(userId)") {
            defaults.removeObject(forKey: key)
        }

        DispatchQueue.main.async {
            self.currentUser = nil
            self.userProfile = nil
            self.profileLookup = .loading
        }
    }

    /// Optional fallback guest mode if needed by product flows.
    func signInAnonymously() async {
        do {
            let authResult = try await Auth.auth().signInAnonymously()
            DispatchQueue.main.async {
                self.currentUser = authResult.user
            }
        } catch {
            print("Failed to sign in anonymously: \(error)")
        }
    }
    
    /// Fetches the current user's profile from Firestore
    func fetchProfile() async {
        guard let userId = currentUser?.uid else { return }
        if profileLookup == .failed {
            profileLookup = .loading
        }
        do {
            let document = try await db.collection("profiles").document(userId).getDocument()
            guard currentUser?.uid == userId else { return }

            // A profile this version cannot read is set up again, like a missing one.
            guard let data = document.data(),
                  let profile = try? Firestore.Decoder().decode(Profile.self, from: data) else {
                userProfile = nil
                profileLookup = .missing
                return
            }
            userProfile = profile
            NotificationManager.shared.ensureDailyMusicNotification(for: profile)
        } catch {
            print("Failed to fetch profile: \(error)")
            if currentUser?.uid == userId {
                profileLookup = .failed
            }
        }
    }
    
    /// Updates or creates user profile in Firestore
    func saveProfile(_ profile: Profile) async throws {
        guard let userId = currentUser?.uid else {
            throw FirebaseManagerError.unauthenticated
        }
        var updatedProfile = profile
        if updatedProfile.id == nil {
            updatedProfile.id = UUID(uuidString: userId)
        }

        let data = try Firestore.Encoder().encode(updatedProfile)
        let document = db.collection("profiles").document(userId)
        try await requireServer(for: document)
        try await document.setData(data, merge: true)
        guard currentUser?.uid == userId else { return }

        userProfile = updatedProfile
        NotificationManager.shared.ensureDailyMusicNotification(for: updatedProfile)
    }

    /// Without a connection Firestore only queues a write, and waiting for it never
    /// ends. A read from the server fails instead, after ten seconds at the latest.
    private func requireServer(for document: DocumentReference) async throws {
        do {
            _ = try await document.getDocument(source: .server)
        } catch let error as FirestoreErrorCode where error.code == .unavailable {
            throw FirebaseManagerError.offline
        } catch {
            // Reachable: the write itself will say what is wrong.
            print("Firestore check failed: \(error)")
        }
    }
}
