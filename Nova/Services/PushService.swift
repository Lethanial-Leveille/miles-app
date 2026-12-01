import SwiftUI
import UIKit
import UserNotifications

// Push notifications: asking iOS for permission, learning this phone's APNs token, and telling
// the Pi about it so reminders and timers reach the phone and not only the room.
//
// The order of events matters, because the three can happen in any order on a launch:
//   1. The user is logged in, so enable() asks permission and asks iOS to register.
//   2. iOS answers later with a token, through AppDelegate.
//   3. The token goes to the Pi, which needs a login to accept it.
// Steps 2 and 3 both end in syncToken(), which does nothing until it has both a token and a
// login, so whichever arrives last is the one that sends.
enum PushService {

    private static let tokenKey = "pushDeviceToken"

    // Which Apple host the Pi should send this phone's pushes to. A build run from Xcode in
    // Debug is signed for the sandbox host; an archive sent to TestFlight is signed for
    // production, and a token is refused by the wrong one. A Release build run straight from
    // Xcode is signed for sandbox but would say production here, so run Xcode builds as Debug.
    static var environment: String {
        #if DEBUG
        return "sandbox"
        #else
        return "production"
        #endif
    }

    // Asks permission (iOS only shows the prompt the first time) and then registers for a token.
    // Called on every login, because Apple wants registration repeated each launch: the token is
    // allowed to change.
    static func enable() async {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else { return }
        registerCategories()
        UIApplication.shared.registerForRemoteNotifications()
    }

    // The Approve and Skip buttons on a text approval push. Both need the phone unlocked, and both
    // open the app, because the decision is sent with his full login, which may need Face ID.
    nonisolated static let approvalCategory = PushIDs.approvalCategory
    nonisolated static let approveAction = PushIDs.approveAction
    nonisolated static let skipAction = PushIDs.skipAction

    // The Canceled button says what it does on the lock screen, because it emails the family
    // and cannot be undone.
    nonisolated static let canceledTitle = "Canceled, emails family"

    static func registerCategories() {
        let secured: UNNotificationActionOptions = [.authenticationRequired, .foreground]
        let approve = UNNotificationAction(identifier: PushIDs.approveAction, title: "Approve", options: secured)
        let skip = UNNotificationAction(identifier: PushIDs.skipAction, title: "Skip",
                                        options: [.authenticationRequired, .foreground, .destructive])
        let approval = UNNotificationCategory(identifier: PushIDs.approvalCategory, actions: [approve, skip],
                                              intentIdentifiers: [], options: [])
        // A session follow up: did it happen, or was it canceled
        let completed = UNNotificationAction(identifier: PushIDs.statusCompletedAction, title: "Completed",
                                             options: secured)
        let canceled = UNNotificationAction(identifier: PushIDs.statusCanceledAction, title: canceledTitle,
                                            options: [.authenticationRequired, .foreground, .destructive])
        let statusSkip = UNNotificationAction(identifier: PushIDs.statusSkipAction, title: "Skip", options: secured)
        let status = UNNotificationCategory(identifier: PushIDs.statusCategory,
                                            actions: [completed, canceled, statusSkip],
                                            intentIdentifiers: [], options: [])
        // "Want to reschedule?" after a cancel
        let yes = UNNotificationAction(identifier: PushIDs.yesAction, title: "Yes", options: secured)
        let no = UNNotificationAction(identifier: PushIDs.noAction, title: "No", options: secured)
        let yesNo = UNNotificationCategory(identifier: PushIDs.yesNoCategory, actions: [yes, no],
                                           intentIdentifiers: [], options: [])
        // A Hevy or coach card: no buttons at all, so a tap opens it in Approvals with its whole
        // before and after
        let review = UNNotificationCategory(identifier: PushIDs.reviewCategory, actions: [],
                                            intentIdentifiers: [], options: [])
        // iOS replaces the whole set on every call, so every category goes in together.
        UNUserNotificationCenter.current().setNotificationCategories(
            [approval, status, yesNo, review, watchdogCategory()])
    }

    // The Mac missed a scheduled job (the 7 PM drafts, the 9 PM summaries). Three answers, each
    // sent with his full login: run it when the Mac next checks in, ask again at 7 AM, or drop it.
    nonisolated static let watchdogCategoryID = PushIDs.watchdogCategory
    nonisolated static let retryAction = PushIDs.retryAction
    nonisolated static let remindAction = PushIDs.remindAction
    nonisolated static let skipTonightAction = PushIDs.skipTonightAction

    private static func watchdogCategory() -> UNNotificationCategory {
        let retry = UNNotificationAction(identifier: retryAction, title: "Retry when awake",
                                         options: [.authenticationRequired, .foreground])
        let remind = UNNotificationAction(identifier: remindAction, title: "Remind me at 7 AM",
                                          options: [.authenticationRequired, .foreground])
        let skip = UNNotificationAction(identifier: skipTonightAction, title: "Skip tonight",
                                        options: [.authenticationRequired, .foreground, .destructive])
        return UNNotificationCategory(identifier: watchdogCategoryID, actions: [retry, remind, skip],
                                      intentIdentifiers: [], options: [])
    }

    static func decideWatchdog(alertID: Int, decision: String) async {
        do {
            let message = try await APIService.decideWatchdog(id: alertID, decision: decision)
            await confirm(message)
        } catch {
            await confirm("Not recorded: \(error.localizedDescription)")
        }
    }

    // A tap on a MILES push, a button or the notification itself: routed (PushRouting, pure), then
    // carried out. The debug fixtures' -novaPushRoutes "button:..." comes through here too.
    static func handle(_ input: PushInput) async {
        PushLog.received(input)
        let route = PushRouting.route(input)
        PushLog.chosen(route)
        switch route {
        case .watchdog(let id, let decision):
            await decideWatchdog(alertID: id, decision: decision)
        case .decide(let id, let decision):
            await decide(approvalID: id, decision: decision)
        case .localNote(let text):
            await confirm(text)
        case .none:
            break
        default:
            PushRouter.shared.deliver(route)
        }
    }

    // One tap on one request: approve or skip a text, choose a status or a yes or no, or skip a
    // follow up. The result is shown as a local notification, so he knows whether it went
    // through, and then the request itself is opened in Nova, not the home screen.
    static func decide(approvalID: Int, decision: ApprovalDecision) async {
        // The same lock the in app engine uses: a request already being sent from a screen is not
        // sent again from here, and the other way round
        guard ApprovalLockBox.shared.acquire(approvalID) else {
            await confirm("Already being sent in Nova. Open it to see the result.")
            ApprovalRouter.shared.refresh()
            PushRouter.shared.deliver(.openApproval(id: approvalID))
            return
        }
        defer { ApprovalLockBox.shared.release(approvalID) }
        do {
            var message: String
            switch decision {
            case .approve:
                // An old category push may be a Hevy card or a coach note (before backend 1808c65
                // every card came as MILES_APPROVAL). Read it first: a Pi card, or one that cannot
                // be read, is opened in Approvals instead, never approved unseen.
                let kind = try? await APIService.fetchApproval(id: approvalID).kind
                if case .open(let note) = PushRouting.lockScreenApprove(kind: kind) {
                    await confirm(note)
                    ApprovalRouter.shared.refresh()
                    PushRouter.shared.deliver(.openApproval(id: approvalID))
                    return
                }
                try await APIService.decideApproval(id: approvalID, approve: true)
                message = PushRouting.approvedLine(kind: kind)
            case .skip:
                try await APIService.decideApproval(id: approvalID, approve: false)
                message = confirmation(decision)
            case .choose(let choice):
                // Worded from the request the Pi returned, not from the tap
                let returned = try await APIService.chooseApproval(id: approvalID, choice: choice)
                message = Approval.confirmation(choice: choice, returned: returned)
            }
            await confirm(message)
        } catch {
            await confirm("Not recorded: \(error.localizedDescription)")
        }
        ApprovalRouter.shared.refresh()
        PushRouter.shared.deliver(.openApproval(id: approvalID))
    }

    nonisolated static func confirmation(_ decision: ApprovalDecision) -> String {
        switch decision {
        case .approve: return PushRouting.approvedLine(kind: nil)
        case .skip: return "Skipped. Nothing will be done."
        case .choose("Completed"): return "Completed. The Mac will mark it in Evallo."
        case .choose("Canceled"): return "Canceled. The Mac will cancel it in Evallo and email the family."
        case .choose("No"): return "No. Nothing will be done."
        case .choose(let other): return "\(other). Recorded."
        }
    }

    fileprivate static func confirm(_ body: String) async {
        let content = UNMutableNotificationContent()
        content.title = "Nova"
        content.body = body
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    // True when the user turned notifications off for Nova in iOS Settings, which nothing the
    // app or the Pi does can undo
    static func permissionDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    // iOS hands over raw bytes. APNs and the Pi both use the hex spelling of them.
    static func didReceive(deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(hex, forKey: tokenKey)
        Task { await syncToken() }
    }

    // Sends the token to the Pi. Silent when there is no login yet, since the login calls enable()
    // and that brings the token back through here.
    static func syncToken() async {
        guard let token = UserDefaults.standard.string(forKey: tokenKey),
              KeychainHelper.read(forKey: Constants.Keychain.accessToken) != nil
        else { return }
        do {
            try await APIService.registerPushDevice(
                token: token, environment: environment, deviceName: UIDevice.current.name)
        } catch {
            print("[Nova] Push registration failed: \(error.localizedDescription)")
        }
    }

    // Called before logging out, while the login still works, so a phone nobody is signed in on
    // stops receiving Nova's messages. Best effort: a failure must not trap anyone logged in.
    static func unregister() async {
        guard let token = UserDefaults.standard.string(forKey: tokenKey) else { return }
        try? await APIService.unregisterPushDevice(token: token)
    }

    // Asks the Pi to send a notification now, and returns how many phones Apple accepted it for
    static func sendTest() async throws -> Int {
        try await APIService.sendTestPush()
    }
}

// UIKit still owns the callbacks for the push token, and SwiftUI has no way to receive them
// without an app delegate. NovaApp attaches this one with UIApplicationDelegateAdaptor.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        #if DEBUG
        // The component gallery runs nothing that could reach the Pi
        if GalleryLaunch.isRequested { return true }
        // -novaFixtures starts no location monitoring either
        if NovaFixtures.isActive { return true }
        #endif
        // A geofence crossing can be what launched the app, and is only delivered once the
        // monitor exists again
        Task { await LocationService.resume() }
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        PushService.didReceive(deviceToken: deviceToken)
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        // Fails on a simulator without a signed-in Apple ID, and on a build with no push entitlement
        print("[Nova] Could not register for push: \(error.localizedDescription)")
    }

    // A tap on a MILES push. The payload is turned into one route by PushRouting (pure, and
    // checked in Tests/PushRouteChecks.swift); the route is then held by PushRouter until the home
    // shell is on screen. A button decides that one request and then opens it.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let content = response.notification.request.content
        let input = PushInput(userInfo: content.userInfo, category: content.categoryIdentifier,
                              actionID: response.actionIdentifier, threadID: content.threadIdentifier,
                              title: content.title, body: content.body)
        await PushService.handle(input)
    }

    // iOS stays quiet about a notification that arrives while its app is open, unless told
    // otherwise. A reminder that comes due while Nova is on screen should still show.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // A push that arrives while the app is open may be a new request (or a decided one): the
        // waiting list, and so the pinned card, is read again
        await MainActor.run { ApprovalRouter.shared.refresh() }
        return [.banner, .list, .sound]
    }
}
