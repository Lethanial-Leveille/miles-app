import SwiftUI

@main
struct NovaApp: App {
    // Push tokens arrive through UIKit callbacks that SwiftUI cannot receive on its own
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var authManager = AuthManager()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        // Before anything can make a request, so the shared session already answers locally
        NovaFixtures.install()
        #endif
    }

    // -novaFixtures runs with no push registration, Health sync or location, and no network
    private var fixturesActive: Bool {
        #if DEBUG
        return NovaFixtures.isActive
        #else
        return false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if CommandLine.arguments.contains("-NovaUITestTasks") {
                UITestTasksHarness()
                    .preferredColorScheme(.dark)
            } else if GalleryLaunch.isRequested {
                ComponentGallery()
                    .preferredColorScheme(.dark)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            } else {
                app
            }
            #else
            app
            #endif
        }
    }

    private var app: some View {
        Group {
            if authManager.isAuthenticated {
                HomeShell()
            } else {
                LoginView()
                    .task { await attemptBiometricResume() }
            }
        }
        .environmentObject(authManager)
        // nova://session/<id> and nova://sessions, from a link or a Shortcut. Held by the
        // router until the home shell is up, so a link opened while logged out still lands.
        .onOpenURL { url in
            SessionRouter.shared.handle(url: url)
        }
        .preferredColorScheme(.dark)
        // Icon buttons have fixed frames; past this size their symbols would spill out
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                authManager.validateSession()
                if authManager.isAuthenticated && !fixturesActive {
                    Task { await HealthService.syncIfDue() }
                }
            }
        }
        // Runs at launch and again at each login, so whoever is signed in has their
        // own health data synced
        .task(id: authManager.isAuthenticated) {
            if authManager.isAuthenticated && !fixturesActive {
                await HealthService.syncIfDue()
            }
        }
        // Runs at launch and again at each login, so a push token is always registered
        // for whoever is signed in
        .task(id: authManager.isAuthenticated) {
            if authManager.isAuthenticated && !fixturesActive {
                // First, so background writes have their token before anything needs one
                await DeviceToken.ensure()
                await PushService.enable()
            }
        }
    }

    // On launch, try to skip the password screen if a valid token exists in Keychain
    private func attemptBiometricResume() async {
        do {
            try await authManager.loginWithBiometrics()
        } catch {
            // Token invalid or FaceID cancelled — stay on login screen
        }
    }
}
