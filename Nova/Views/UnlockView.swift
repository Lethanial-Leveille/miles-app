import SwiftUI

// The way into the app (Unlock2), and the hand over to Home.
//
// Before Face ID: the desk enclosure with the light bar asleep in it, the wordmark above, and
// "Unlock with Face ID" below, with the password behind "Use password". Face ID is asked for as
// soon as the screen shows, as before.
//
// The bar sleeps exactly where Talk's bar will be: the stage lays out an invisible copy of Home's
// header and places the bar with Talk's own rule (TalkHome.barTop). On success the stage gives way
// to Home in the same frame, and Home draws the same enclosure and bar there, then runs the unlock
// on its own clock: the bar lights, the enclosure fades and grows away while the bar stays put,
// then the header, the greeting and the status line arrive (HomeShell, UnlockTimeline). Only the
// lock screen's controls fade out on their own, over the first moments.
//
// "Connected to your Pi" is not shown here: the Pi's status needs a login, so before Face ID it
// cannot be known (gap 5.8). Home shows it under the greeting once the Pi has answered.
struct UnlockGate: View {
    @EnvironmentObject private var authManager: AuthManager
    // The controls follow the login a moment later, in their own fade; the stage and Home swap
    // in the same frame, with no animation, so the bar never moves
    @State private var controlsShown = false
    // Counts the times the app was locked again, for the controls' identity
    @State private var locks = 0

    var body: some View {
        ZStack {
            if authManager.isAuthenticated {
                // The controls leave as the unlock's clock starts, once Home is drawing: Home's
                // first layout holds the main thread, and a fade started before it is never seen
                HomeShell(unlocking: authManager.unlocked) {
                    withAnimation(Theme.Motion.unlockControlsHide) { controlsShown = false }
                }
            } else {
                UnlockStage()
            }
            // Above Home while they fade, so they leave over the enclosure rather than vanish
            if controlsShown {
                UnlockControls()
                    // A fresh set of controls for every lock: a login that went through leaves
                    // them busy ("Unlocking"), and a session lost before they had gone (a 401, or
                    // the token found expired on return) must not bring that back disabled
                    .id(locks)
                    .transition(.opacity)
                    // A view on its way out of a ZStack is drawn under the others unless it
                    // keeps its place
                    .zIndex(1)
                    // Once Home is taking over they are only fading out: VoiceOver moves on
                    .accessibilityHidden(authManager.isAuthenticated)
            }
        }
        // Shown on the lock screen at once; hidden at once on a launch already signed in, and by
        // Home's unlock otherwise
        .onChange(of: authManager.isAuthenticated, initial: true) { old, signedIn in
            if !signedIn && old != signedIn { locks += 1 }
            if !signedIn || old == signedIn { controlsShown = !signedIn }
        }
        #if DEBUG
        .task { await FixtureUnlock.deliverRoutesIfAsked() }
        #endif
    }
}

// The enclosure and the sleeping bar, in Talk's slot. Never moves for the keyboard, because Home's
// Talk area has no keyboard when it takes over.
struct UnlockStage: View {
    @State private var height: CGFloat = 0

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                Color.clear.frame(height: TalkHome.barTop(height: height))
                ZStack(alignment: .topLeading) {
                    UnlockEnclosure(center: CGPoint(x: Theme.Bar.glowWidth / 2,
                                                    y: LightBar.barTop + Theme.Bar.height / 2))
                    LightBar(state: .asleep)
                }
                .frame(width: Theme.Bar.glowWidth, height: LightBar.frameHeight)
                #if DEBUG
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    UnlockRecorder.shared.lockBar = LightBar.barRect(in: frame)
                    UnlockRecorder.shared.stage = "locked"
                }
                #endif
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .novaHeaderBar { ShellHeaderPlaceholder() }
            .ignoresSafeArea(.keyboard)
        }
        .accessibilityHidden(true)
    }
}

// An invisible copy of Home's header: it holds the same room at the top, at every text size
struct ShellHeaderPlaceholder: View {
    var body: some View {
        HomeShell.headerRow(selection: .constant(.talk), today: {}, menu: {})
            .hidden()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// The wordmark, Face ID, the password, and a failure in words
struct UnlockControls: View {
    @EnvironmentObject private var authManager: AuthManager

    @State private var password = ""
    @State private var showPassword = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    @FocusState private var fieldFocused: Bool

    var body: some View {
        // At the bottom of the screen above the keyboard. When they do not fit (the largest text,
        // the keyboard up, a long failure, a small phone) they scroll below the header instead of
        // pushing into it.
        GeometryReader { proxy in
            ScrollView {
                controls
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .bottom)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.bottom)
        }
        // The wordmark sits in the header's room, growing downward at large text sizes so the
        // header's own height, and so the bar's place, never changes
        .novaHeaderBar {
            ShellHeaderPlaceholder()
                .overlay(alignment: .top) {
                    Text("Nova")
                        .novaDisplay(Theme.TypeSize.wordmark)
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize()
                        .accessibilityAddTraits(.isHeader)
                }
        }
        // Once Home is taking over, these are only fading out
        .allowsHitTesting(!authManager.isAuthenticated)
        // Face ID first: asked for as soon as the lock screen shows, as before. A cancel or a
        // failure here stays quiet; the button asks again and says why it failed.
        .task { await attemptBiometricResume() }
    }

    private var controls: some View {
        VStack(spacing: Theme.Unlock.controlsGap) {
            if let errorMessage {
                failureLine(errorMessage)
                    .transition(.opacity)
            }

            if showPassword {
                passwordField
                PillButton(isLoading ? "Unlocking" : "Unlock", size: .large, action: attemptPassword)
                    .disabled(isLoading || password.isEmpty)
                    .accessibilityIdentifier("unlock.passwordButton")
                textButton("Use Face ID") { toggle(password: false) }
            } else {
                PillButton(isLoading ? "Unlocking" : "Unlock with Face ID", size: .large, action: attemptBiometric)
                    .disabled(isLoading)
                    .accessibilityIdentifier("unlock.faceID")
                textButton("Use password") { toggle(password: true) }
            }
        }
        .padding(.horizontal, Theme.Unlock.controlsSide)
        // Clear of the wordmark, which grows down out of the header at large text sizes
        .padding(.top, Theme.Unlock.controlsTop)
        .padding(.bottom, Theme.Unlock.controlsBottom)
        .animation(Theme.Motion.standard, value: showPassword)
        .animation(Theme.Motion.standard, value: errorMessage)
    }

    // MARK: Parts

    private var passwordField: some View {
        SecureField("", text: $password, prompt: Text("Password").foregroundStyle(Theme.textMuted))
            .novaText(Theme.TypeSize.body)
            .foregroundStyle(Theme.textPrimary)
            .tint(Theme.accent)
            .textContentType(.password)
            .submitLabel(.go)
            .focused($fieldFocused)
            .onSubmit { if !password.isEmpty { attemptPassword() } }
            .padding(.horizontal, Theme.Pill.horizontalPadding)
            .frame(minHeight: Theme.Size.buttonLarge)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().stroke(Theme.border, lineWidth: Theme.Size.hairline))
            .disabled(isLoading)
            .accessibilityLabel("Password")
            .accessibilityIdentifier("unlock.password")
    }

    // A failure is said in words, beside the warning symbol in primary text, never in red
    private func failureLine(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: Theme.warningSymbol)
                .fontWeight(Theme.Icon.weight)
                .accessibilityHidden(true)
            Text(text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .novaCaption()
        .foregroundStyle(Theme.textPrimary)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("unlock.error")
    }

    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .novaText(Theme.TypeSize.control, weight: .medium)
                .foregroundStyle(Theme.textMuted)
                .multilineTextAlignment(.center)
                .frame(minWidth: Theme.Size.minTouch, minHeight: Theme.Size.minTouch)
                .padding(.horizontal, Theme.Space.gap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
    }

    // MARK: Actions

    private func toggle(password show: Bool) {
        errorMessage = nil
        showPassword = show
        fieldFocused = show
    }

    private func attemptBiometric() {
        errorMessage = nil
        isLoading = true
        Task {
            do {
                try await authManager.loginWithBiometrics()
            } catch {
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }

    private func attemptPassword() {
        errorMessage = nil
        isLoading = true
        // The keyboard goes before Home takes over, so Talk's area is its full height from the
        // first frame and the bar does not move
        fieldFocused = false
        let given = password
        Task {
            do {
                try await authManager.login(password: given)
            } catch {
                errorMessage = error.localizedDescription
                isLoading = false
                // The field is disabled until this update lands, and a disabled field cannot
                // take focus, so the keyboard comes back on the next turn
                Task { @MainActor in fieldFocused = true }
            }
        }
    }

    private func attemptBiometricResume() async {
        #if DEBUG
        // -novaUnlockStart password|typed|refused: opens on the password (typed: with something
        // typed and the keyboard up), or on a refused password, for the screenshots
        switch FixtureUnlock.start {
        case "password":
            showPassword = true
            return
        case "typed":
            showPassword = true
            password = "not it"
            fieldFocused = true
            return
        case "refused":
            showPassword = true
            password = "not it"
            attemptPassword()
            return
        default: break
        }
        #endif
        do {
            try await authManager.loginWithBiometrics()
        } catch {
            // No saved session, or Face ID cancelled: stay on the lock screen, quietly
            #if DEBUG
            if FixtureUnlock.start == "failed" { errorMessage = error.localizedDescription }
            #endif
        }
    }
}

#Preview {
    UnlockGate()
        .environmentObject(AuthManager())
}
