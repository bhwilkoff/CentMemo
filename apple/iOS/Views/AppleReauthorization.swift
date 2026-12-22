#if os(iOS) || os(macOS)
import AuthenticationServices
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Deleting an account asks Apple once more for a fresh authorization code,
/// which the server trades for Apple's token and revokes (Decision 075).
/// Nothing is kept.
final class AppleReauthorization: NSObject {
    enum Outcome: Equatable { case code(String), canceled, unavailable }

    private var continuation: CheckedContinuation<Outcome, Never>?

    static func ask() async -> Outcome { await AppleReauthorization().run() }

    private func run() async -> Outcome {
        await withCheckedContinuation { c in
            continuation = c
            let controller = ASAuthorizationController(authorizationRequests: [ASAuthorizationAppleIDProvider().createRequest()])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    private func finish(_ outcome: Outcome) {
        continuation?.resume(returning: outcome)
        continuation = nil
    }
}

extension AppleReauthorization: ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let credential = authorization.credential as? ASAuthorizationAppleIDCredential
        if let data = credential?.authorizationCode, let code = String(data: data, encoding: .utf8) { finish(.code(code)) }
        else { finish(.unavailable) }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        finish((error as? ASAuthorizationError)?.code == .canceled ? .canceled : .unavailable)
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        #if os(iOS)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first.map { UIWindow(windowScene: $0) } ?? UIWindow()
        #else
        return NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first ?? NSWindow()
        #endif
    }
}
#endif
