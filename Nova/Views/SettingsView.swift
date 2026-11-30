import SwiftUI

// Settings2: four groups, You, Nova, Connections and System, each a card of rows. Every row the
// screen ever had is here, moved into the group it belongs to; the mockup's rows with nothing
// behind them are hidden rather than invented (a voice choice, a city for weather, a calendar
// count, Tutoring, Oura and Hevy, "backed up last night": gap 5.7). "Talk opens first" is local
// only. No bedtime fields yet: that is a later backend phase.
struct SettingsView: View {
    @EnvironmentObject var authManager: AuthManager
    @AppStorage("autoSendOnStop") private var autoSend = false
    @AppStorage(TalkHome.captionsKey) private var talkCaptions = true
    @AppStorage(HomeShell.talkOpensFirstKey) private var talkOpensFirst = true
    @State private var systemStatus: SystemStatus?
    @State private var statusIsLoading = true
    @State private var statusError: String?
    @State private var pendingMemoryCount = 0
    @State private var reminderCount: Int?
    @State private var listSummary: (lists: Int, left: Int)?
    @State private var testPushDetail = "Check that the Pi can reach this phone"
    @State private var testPushIsSending = false
    // A row's line says something went wrong: the warning symbol, in primary text
    @State private var testPushFailed = false
    @State private var homeFailed = false
    @State private var healthFailed = false
    @State private var homeDetail = LocationService.statusLine()
    @State private var homeIsSetting = false
    @State private var healthDetail = HealthService.statusLine()
    @State private var healthIsSyncing = false

    // Read from the bundle so the About row cannot drift from MARKETING_VERSION again
    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    private var memoriesDetail: String {
        switch pendingMemoryCount {
        case 0:  return "View and manage stored knowledge"
        case 1:  return "1 memory awaiting your approval"
        default: return "\(pendingMemoryCount) memories awaiting your approval"
        }
    }

    private var remindersDetail: String {
        switch reminderCount {
        case nil: return "Timers and reminders Nova is holding"
        case 0:   return "Nothing pending"
        case 1:   return "1 pending"
        case let count?: return "\(count) pending"
        }
    }

    private var listsDetail: String {
        switch listSummary {
        case nil: return "Grocery and every other list"
        case let (lists, left)?:
            let listWord = lists == 1 ? "list" : "lists"
            let itemWord = left == 1 ? "item" : "items"
            return "\(lists) \(listWord), \(left) \(itemWord) to get"
        }
    }

    // What the Pi's status row says: checking, the Pi's own word, or why it could not be read
    private var statusDetail: String {
        if statusIsLoading { return "Checking" }
        if let statusError { return "Could not reach the Pi. \(statusError)" }
        guard let status = systemStatus?.status else { return "Unknown" }
        return ["ok", "online"].contains(status.lowercased()) ? "Online" : status.prefix(1).uppercased() + status.dropFirst()
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    SectionLabel("You")
                        .padding(.top, Theme.Space.gap / 2)
                    CardGroup {
                        MenuRowLabel(title: Greeting.name, detail: "Signed in", showsChevron: false)
                        logoutRow
                    }

                    SectionLabel("Nova")
                        .padding(.top, Theme.Space.gap)
                    CardGroup {
                        toggleRow("Talk opens first", detail: "Open on Talk instead of Chat",
                                  isOn: $talkOpensFirst, id: "settings.talkOpensFirst")
                        toggleRow("Talk captions", detail: "Show Nova's reply as subtitles while she speaks",
                                  isOn: $talkCaptions, id: "settings.talkCaptions")
                        toggleRow("Auto-send on stop", detail: "Send transcript automatically when recording stops",
                                  isOn: $autoSend, id: "settings.autoSend")
                        testPushRow
                        NavigationLink(value: ShellRoute.memory) {
                            MenuRowLabel(title: "Memory", detail: memoriesDetail)
                        }
                        .buttonStyle(MenuRowStyle())
                        NavigationLink(value: ShellRoute.approvals) {
                            MenuRowLabel(title: "Approvals",
                                         detail: "Texts and Evallo edits the Mac will do only if you approve")
                        }
                        .buttonStyle(MenuRowStyle())
                        NavigationLink(value: ShellRoute.lists) {
                            MenuRowLabel(title: "Lists", detail: listsDetail)
                        }
                        .buttonStyle(MenuRowStyle())
                        NavigationLink(value: ShellRoute.reminders) {
                            MenuRowLabel(title: "Reminders and timers", detail: remindersDetail)
                        }
                        .buttonStyle(MenuRowStyle())
                    }

                    SectionLabel("Connections")
                        .padding(.top, Theme.Space.gap)
                    CardGroup {
                        NavigationLink(value: ShellRoute.calendar) {
                            MenuRowLabel(title: "Your week", detail: "Every calendar, with edits on MILES")
                        }
                        .buttonStyle(MenuRowStyle())
                        homeRow
                        healthRow
                    }

                    SectionLabel("System")
                        .padding(.top, Theme.Space.gap)
                    CardGroup {
                        Button {
                            Task { await loadStatus() }
                        } label: {
                            MenuRowLabel(title: "Pi status", detail: statusDetail,
                                         detailFailed: statusError != nil, showsChevron: false)
                        }
                        .buttonStyle(MenuRowStyle())
                        .accessibilityHint("Checks again")
                        NavigationLink(value: ShellRoute.system) {
                            MenuRowLabel(title: "Diagnostics", detail: "Services, uptime, temperature, latency")
                        }
                        .buttonStyle(MenuRowStyle())
                        MenuRowLabel(title: "Nova", detail: "Version \(appVersion), the M.I.L.E.S. interface",
                                     showsChevron: false)
                    }
                }
                .padding(.horizontal, Theme.Space.margin)
                // onAppear rather than task, so the counts update after returning from Memory
                .onAppear {
                    Task { await loadPendingMemoryCount() }
                    Task { await loadReminderCount() }
                    Task { await loadPlanningCounts() }
                    // The last crossing may have changed while another screen was up
                    if !homeIsSetting { homeDetail = LocationService.statusLine(); homeFailed = false }
                }
            }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: "Settings", padded: false) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await loadStatus() }
    }

    // MARK: Rows

    // A setting with a switch: the title and what it does, and the switch at the trailing edge
    private func toggleRow(_ title: String, detail: String, isOn: Binding<Bool>, id: String) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .novaText(Theme.TypeSize.body)
                    .foregroundStyle(Theme.textPrimary)
                Text(detail)
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
            }
            .multilineTextAlignment(.leading)
        }
        .tint(Theme.accent)
        .padding(.horizontal, Theme.Space.cardPadding)
        .padding(.vertical, Theme.Space.buttonGap)
        .frame(maxWidth: .infinity, minHeight: Theme.Rows.menu, alignment: .leading)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityIdentifier(id)
    }

    private var testPushRow: some View {
        Button {
            Task { await sendTestPush() }
        } label: {
            MenuRowLabel(title: "Send test notification", detail: testPushDetail,
                         detailFailed: testPushFailed, showsChevron: false)
        }
        .buttonStyle(MenuRowStyle())
        .disabled(testPushIsSending)
    }

    private var homeRow: some View {
        Button {
            Task { await setHome() }
        } label: {
            MenuRowLabel(title: "Home", detail: homeDetail, detailFailed: homeFailed, showsChevron: false)
        }
        .buttonStyle(MenuRowStyle())
        .disabled(homeIsSetting)
    }

    private var healthRow: some View {
        Button {
            Task { await syncHealth() }
        } label: {
            MenuRowLabel(title: "Apple Health", detail: healthDetail, detailFailed: healthFailed,
                         showsChevron: false)
        }
        .buttonStyle(MenuRowStyle())
        .disabled(healthIsSyncing || !HealthService.isAvailable)
    }

    private var logoutRow: some View {
        Button {
            // Unregister first: it needs the login that logout is about to remove
            Task {
                await PushService.unregister()
                authManager.logout()
            }
        } label: {
            MenuRowLabel(title: "Log out", showsChevron: false)
        }
        .buttonStyle(MenuRowStyle())
    }

    // MARK: Data loading

    private func loadStatus() async {
        statusIsLoading = true
        statusError = nil
        do {
            systemStatus = try await APIService.fetchStatus()
        } catch {
            statusError = error.localizedDescription
        }
        statusIsLoading = false
    }

    private func setHome() async {
        homeIsSetting = true
        homeDetail = "Locating"
        homeFailed = false
        defer { homeIsSetting = false }
        do {
            try await LocationService.setHomeHere()
            homeDetail = LocationService.statusLine()
        } catch {
            homeDetail = error.localizedDescription
            homeFailed = true
        }
    }

    private func sendTestPush() async {
        testPushIsSending = true
        testPushDetail = "Sending"
        testPushFailed = false
        defer { testPushIsSending = false }

        if await PushService.permissionDenied() {
            testPushDetail = "Notifications are off for Nova. Turn them on in iOS Settings."
            testPushFailed = true
            return
        }
        do {
            let sent = try await PushService.sendTest()
            testPushDetail = "Sent to \(sent) \(sent == 1 ? "phone" : "phones"). It should arrive in a few seconds."
        } catch {
            testPushDetail = error.localizedDescription
            testPushFailed = true
        }
    }

    private func syncHealth() async {
        healthIsSyncing = true
        healthDetail = "Syncing"
        healthFailed = false
        defer { healthIsSyncing = false }
        do {
            // The first tap asks for access; later taps just sync
            if HealthService.isEnabled {
                try await HealthService.sync()
            } else {
                try await HealthService.connect()
            }
            healthDetail = HealthService.statusLine()
        } catch {
            healthDetail = error.localizedDescription
            healthFailed = true
        }
    }

    private func loadReminderCount() async {
        // Same as the memory count: a hint, silent if it fails
        if let reminders = try? await APIService.fetchReminders() {
            reminderCount = reminders.count
        }
    }

    private func loadPlanningCounts() async {
        // Hints on rows like the others, silent if they fail
        if let lists = try? await APIService.fetchLists() {
            listSummary = (lists.count, lists.reduce(0) { $0 + $1.unchecked })
        }
    }

    private func loadPendingMemoryCount() async {
        // A hint on a row, not worth an error message if it fails
        if let pending = try? await APIService.fetchPendingMemories() {
            pendingMemoryCount = pending.count
        }
    }
}
