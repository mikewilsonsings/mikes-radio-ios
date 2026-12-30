import AuthenticationServices
import Foundation
import UIKit

/// Runs WebAuthn / Passkey sign-in and passkey registration inside an in-app
/// `ASWebAuthenticationSession` sheet so Face ID, Touch ID, iCloud Keychain,
/// 1Password, and hardware security keys work reliably on ALL iOS installs
/// (both signed App Store / TestFlight builds and unsigned sideloaded IPAs).
@MainActor
final class PasskeyAuthManager: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = PasskeyAuthManager()

    private var activeSession: ASWebAuthenticationSession?

    private override init() {
        super.init()
    }

    static func isCancelled(_ error: Error) -> Bool {
        let nsErr = error as NSError
        return nsErr.domain == ASWebAuthenticationSessionErrorDomain
            && nsErr.code == ASWebAuthenticationSessionError.canceledLogin.rawValue
    }

    func startPasskeyLogin(
        identifier: String,
        nextPath: String,
        completion: @escaping @MainActor @Sendable (Result<URL, Error>) -> Void
    ) {
        let safeNext = (nextPath.hasPrefix("/") && !nextPath.hasPrefix("//") && !nextPath.hasPrefix("/login"))
            ? nextPath : "/"
        var comps = URLComponents(string: "https://club.mikesradio.com/login")
        var items = [
            URLQueryItem(name: "app_passkey", value: "login"),
            URLQueryItem(name: "next", value: safeNext)
        ]
        let trimmedId = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedId.isEmpty {
            items.append(URLQueryItem(name: "identifier", value: trimmedId))
        }
        comps?.queryItems = items
        guard let url = comps?.url else {
            completion(.failure(NSError(domain: "PasskeyAuthManager", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid passkey login URL."])))
            return
        }
        startSession(url: url, completion: completion)
    }

    func startPasskeyRegister(
        ticket: String,
        passkeyName: String,
        completion: @escaping @MainActor @Sendable (Result<URL, Error>) -> Void
    ) {
        let trimmedTicket = ticket.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTicket.isEmpty else {
            completion(.failure(NSError(domain: "PasskeyAuthManager", code: -2, userInfo: [NSLocalizedDescriptionKey: "Missing passkey setup ticket."])))
            return
        }
        var comps = URLComponents(string: "https://club.mikesradio.com/api/auth/passkey/app-register")
        var items = [URLQueryItem(name: "ticket", value: trimmedTicket)]
        let trimmedName = String(passkeyName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
        if !trimmedName.isEmpty {
            items.append(URLQueryItem(name: "name", value: trimmedName))
        }
        comps?.queryItems = items
        guard let url = comps?.url else {
            completion(.failure(NSError(domain: "PasskeyAuthManager", code: -3, userInfo: [NSLocalizedDescriptionKey: "Invalid passkey setup URL."])))
            return
        }
        startSession(url: url, completion: completion)
    }

    private func startSession(
        url: URL,
        completion: @escaping @MainActor @Sendable (Result<URL, Error>) -> Void
    ) {
        activeSession?.cancel()
        activeSession = nil

        let session = ASWebAuthenticationSession(
            url: url,
            callbackURLScheme: "mikesradio"
        ) { [weak self] callbackURL, error in
            Task { @MainActor [weak self] in
                self?.activeSession = nil
                if let callbackURL {
                    completion(.success(callbackURL))
                } else if let error {
                    completion(.failure(error))
                } else {
                    let fallback = NSError(
                        domain: ASWebAuthenticationSessionErrorDomain,
                        code: ASWebAuthenticationSessionError.canceledLogin.rawValue,
                        userInfo: [NSLocalizedDescriptionKey: "Passkey authentication was cancelled."]
                    )
                    completion(.failure(fallback))
                }
            }
        }
        session.presentationContextProvider = self
        // Non-ephemeral so Safari can access iCloud Keychain & synced passkeys
        session.prefersEphemeralWebBrowserSession = false
        activeSession = session

        if !session.start() {
            activeSession = nil
            completion(.failure(NSError(domain: "PasskeyAuthManager", code: -4, userInfo: [NSLocalizedDescriptionKey: "Could not start passkey authentication session."])))
        }
    }

    // MARK: - ASWebAuthenticationPresentationContextProviding

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let keyWindow = scenes.flatMap(\.windows).first(where: { $0.isKeyWindow }) {
            return keyWindow
        }
        if let firstWindow = scenes.flatMap(\.windows).first {
            return firstWindow
        }
        return ASPresentationAnchor()
    }
}
