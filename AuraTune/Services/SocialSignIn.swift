import AuthenticationServices
import CryptoKit
import FirebaseAuth
import FirebaseCore
import GoogleSignIn
import UIKit

/// The account a person signs in with instead of an e-mail and password.
enum SocialProvider: String {
    case apple = "apple.com"
    case google = "google.com"
}

/// What Apple or Google returned, ready to hand to Firebase.
struct SocialCredential {
    let credential: AuthCredential
    /// Apple gives the name only the first time an account is used with the app.
    let name: String?
    /// Lets the account's Apple token be revoked when the account is deleted.
    let appleAuthorizationCode: String?
}

enum SocialSignInError: Error {
    case cancelled
    case failed
}

@MainActor
enum SocialSignIn {
    static func credential(from provider: SocialProvider, emailHint: String? = nil) async throws -> SocialCredential {
        switch provider {
        case .apple: return try await AppleSignInRequest().run()
        case .google: return try await google(emailHint: emailHint)
        }
    }

    private static func google(emailHint: String?) async throws -> SocialCredential {
        guard let clientID = FirebaseApp.app()?.options.clientID, let presenter = topViewController() else {
            throw SocialSignInError.failed
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter, hint: emailHint)
            guard let idToken = result.user.idToken?.tokenString else { throw SocialSignInError.failed }
            return SocialCredential(
                credential: GoogleAuthProvider.credential(
                    withIDToken: idToken,
                    accessToken: result.user.accessToken.tokenString
                ),
                name: result.user.profile?.name,
                appleAuthorizationCode: nil
            )
        } catch let error as GIDSignInError where error.code == .canceled {
            throw SocialSignInError.cancelled
        }
    }

    static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
    }

    private static func topViewController() -> UIViewController? {
        var top = keyWindow?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

/// One Sign in with Apple request. It keeps itself alive until Apple answers.
@MainActor
private final class AppleSignInRequest: NSObject, ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<SocialCredential, Error>?
    private var controller: ASAuthorizationController?
    private let nonce = AppleSignInRequest.makeNonce()

    func run() async throws -> SocialCredential {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            self.controller = controller
            controller.performRequests()
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        SocialSignIn.keyWindow ?? ASPresentationAnchor()
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let apple = authorization.credential as? ASAuthorizationAppleIDCredential,
              let token = apple.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
            finish(.failure(SocialSignInError.failed))
            return
        }
        let name = apple.fullName
            .map { PersonNameComponentsFormatter().string(from: $0) }
            .flatMap { $0.isEmpty ? nil : $0 }
        finish(.success(SocialCredential(
            credential: OAuthProvider.appleCredential(withIDToken: token, rawNonce: nonce, fullName: apple.fullName),
            name: name,
            appleAuthorizationCode: apple.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        )))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let isCancelled = (error as? ASAuthorizationError)?.code == .canceled
        finish(.failure(isCancelled ? SocialSignInError.cancelled : SocialSignInError.failed))
    }

    private func finish(_ result: Result<SocialCredential, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        controller = nil
    }

    private static func makeNonce(length: Int = 32) -> String {
        let characters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in characters.randomElement(using: &generator)! })
    }
}
