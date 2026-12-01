import Combine
import Foundation
import LocalAuthentication

@MainActor
final class AuthManager: ObservableObject {
    @Published private(set) var isAuthenticated = false {
        didSet { if oldValue && !isAuthenticated { locks += 1 } }
    }
    // Counts the times a signed in app was locked again. Counted here, not by a view watching
    // isAuthenticated: a session lost before the view saw the login (Home's first layout holds
    // the main thread) would otherwise leave the old, busy lock controls in place.
    @Published private(set) var locks = 0
    // Set with isAuthenticated when a login on the lock screen succeeded, so Home plays the
    // unlock; a launch that is already signed in shows Home at once
    @Published private(set) var unlocked = false

    init() {
        #if DEBUG
        // -novaFixtures: signed in with no login, and the Keychain is never read or written.
        // With -novaUnlock it starts on the lock screen instead (FixtureUnlock).
        if NovaFixtures.isActive {
            isAuthenticated = !FixtureUnlock.isOn
            APIService.onUnauthorized = { [weak self] in
                Task { @MainActor [weak self] in self?.handleUnauthorized() }
            }
            return
        }
        #endif
        if let token = KeychainHelper.read(forKey: Constants.Keychain.accessToken),
           !AuthService.isExpired(token) {
            isAuthenticated = true
        }

        // Wire the 401 callback so any unauthorized response snaps back here
        APIService.onUnauthorized = { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleUnauthorized()
            }
        }
    }

    func login(password: String) async throws {
        #if DEBUG
        if FixtureUnlock.isOn {
            try await FixtureUnlock.login(password: password)
            signedIn()
            return
        }
        #endif
        try await AuthService.login(password: password)
        rememberPasswordForFaceID(password)
        signedIn()
    }

    func loginWithBiometrics() async throws {
        #if DEBUG
        if FixtureUnlock.isOn {
            try await FixtureUnlock.biometrics()
            signedIn()
            return
        }
        #endif
        // With a saved password, reading it back is the Face ID check, and it can start
        // a brand new session even after the hour is up
        if KeychainHelper.biometricProtectedItemExists(forKey: Constants.Keychain.password) {
            guard let password = await KeychainHelper.readBiometricProtected(
                forKey: Constants.Keychain.password,
                reason: "Unlock Nova"
            ) else {
                throw AuthError.biometricsFailed
            }
            try await resumeSession(with: password)
            signedIn()
            return
        }

        // Without one (no device passcode, or no password login on this phone yet),
        // Face ID can only unlock a session that has not expired
        guard let token = KeychainHelper.read(forKey: Constants.Keychain.accessToken) else {
            throw AuthError.tokenMissing
        }
        guard !AuthService.isExpired(token) else {
            throw AuthError.tokenExpired
        }
        try await AuthService.authenticateWithBiometrics()

        // Start every unlock with a full hour instead of whatever was left over
        _ = try? await AuthService.refreshAccessToken(using: token)
        signedIn()
    }

    // A login from the lock screen went through: Home comes up and plays the unlock. Both are
    // set in the same update, so Home is made already knowing it should.
    private func signedIn() {
        unlocked = true
        isAuthenticated = true
        #if DEBUG
        // -novaUnlockLoseSession 0.3: the session is lost that long after the login, once, the
        // way a 401 mid unlock would take it (fixtures only, so no Keychain is touched)
        if FixtureUnlock.isOn, let after = FixtureUnlock.loseSessionAfter, !FixtureUnlock.lostSession {
            FixtureUnlock.lostSession = true
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(after))
                self?.isAuthenticated = false
            }
        }
        #endif
    }

    // Called when the app returns to the foreground, since a token can expire while it sits in the background
    func validateSession() {
        #if DEBUG
        if NovaFixtures.isActive { return }
        #endif
        guard isAuthenticated else { return }
        guard let token = KeychainHelper.read(forKey: Constants.Keychain.accessToken),
              !AuthService.isExpired(token)
        else {
            handleUnauthorized()
            return
        }
    }

    func logout() {
        #if DEBUG
        // Fixtures hold no login, so there is nothing to clear, and the Keychain stays untouched
        if NovaFixtures.isActive { return }
        #endif
        AuthService.logout()
        // Logging out on purpose should mean Face ID cannot walk straight back in
        KeychainHelper.delete(forKey: Constants.Keychain.password)
        // And that the phone stops reporting where it is
        DeviceToken.forget()
        isAuthenticated = false
    }

    // Keeps the saved password, so Face ID on the login screen can recover the session
    func handleUnauthorized() {
        #if DEBUG
        if NovaFixtures.isActive { return }
        #endif
        AuthService.logout()
        isAuthenticated = false
    }

    // MARK: Private

    private func resumeSession(with password: String) async throws {
        if let token = KeychainHelper.read(forKey: Constants.Keychain.accessToken),
           !AuthService.isExpired(token) {
            // A live token only needs renewing, and a failed renewal still leaves it usable
            _ = try? await AuthService.refreshAccessToken(using: token)
            return
        }

        do {
            try await AuthService.login(password: password)
        } catch AuthError.invalidCredentials {
            // The password changed on the Pi, so this copy will never work again
            KeychainHelper.delete(forKey: Constants.Keychain.password)
            throw AuthError.savedPasswordRejected
        }
    }

    private func rememberPasswordForFaceID(_ password: String) {
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return }
        KeychainHelper.saveBiometricProtected(password, forKey: Constants.Keychain.password)
    }
}
