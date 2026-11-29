#if DEBUG
import SwiftUI
import UIKit

// Every direction D component on one screen, for screenshots and review. Debug builds only:
// launch with -novaGallery to show it instead of the app. It makes no network calls and all its
// text is made up. The app's AuthManager is still created at launch, and its init checks whether
// a login token is present in the Keychain (read only, no value is used); nothing else runs.
//
// -novaGallerySection type|buttons|cards|bars   opens scrolled to that section
// -novaGalleryBar ready|listening|thinking|speaking|asleep|marker   shows that one bar alone
// -novaGalleryLevel 0.7   holds the fake audio level still, for a repeatable frame
// -novaGallerySection glass   the floating layout: glass header and message bar, pinned card
// -novaGalleryScroll 260   opens the glass section scrolled down this far
// -novaGalleryPinned NO   opens the glass section without the pinned card (Menu toggles it)
// -novaGallerySection icons   opens at the round buttons
// -novaMatteGlass   draws glass as its Reduce Transparency fallback
enum GalleryLaunch {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-novaGallery")
    }

    // -novaGalleryScroll 260   opens the glass section scrolled down this far
    static var scrollOffset: CGFloat? {
        UserDefaults.standard.string(forKey: "novaGalleryScroll").flatMap(Double.init).map { CGFloat($0) }
    }

    // -novaGalleryPinned NO   opens the glass section without the pinned card
    static var showsPinnedCard: Bool {
        UserDefaults.standard.object(forKey: "novaGalleryPinned") == nil
            || UserDefaults.standard.bool(forKey: "novaGalleryPinned")
    }

    static var section: String? {
        UserDefaults.standard.string(forKey: "novaGallerySection")
    }

    static var pinnedBar: LightBarState? {
        guard let name = UserDefaults.standard.string(forKey: "novaGalleryBar") else { return nil }
        return LightBarState.allCases.first { "\($0)" == name }
    }

    // A fixed level, or a made up voice that rises and falls
    static var level: () -> Float {
        if let text = UserDefaults.standard.string(forKey: "novaGalleryLevel"), let fixed = Float(text) {
            return { fixed }
        }
        return {
            let t = Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60)
            let voice = 0.5 + 0.3 * sin(t * 5.3) + 0.2 * sin(t * 2.1)
            return Float(min(max(voice, 0), 1))
        }
    }
}

struct ComponentGallery: View {
    var body: some View {
        Group {
            if let pinned = GalleryLaunch.pinnedBar {
                BarStage(state: pinned)
            } else if GalleryLaunch.section == "glass" {
                GlassStage()
            } else {
                GalleryScroll()
            }
        }
        .background(Theme.background.ignoresSafeArea())
    }
}

// One bar where Talk puts it, with its state named under it
private struct BarStage: View {
    @State var state: LightBarState

    var body: some View {
        VStack(spacing: 44) {
            Spacer()
            Button {
                let all = LightBarState.allCases
                state = all[(all.firstIndex(of: state)! + 1) % all.count]
            } label: {
                LightBar(state: state, level: GalleryLaunch.level)
                    .frame(width: Theme.Bar.glowWidth, height: LightBar.frameHeight)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Next bar state")

            VStack(spacing: 14) {
                SectionLabel("\(state)", tint: Theme.accent)
                Text("What's on my list today?")
                    .novaDisplay(Theme.TypeSize.talkLine)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Tap the bar for the next state.")
                    .novaText(Theme.TypeSize.lead, lineHeight: 1.5)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 28)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// The real floating layout: the glass header (Today, switch, Menu) over matte content that
// scrolls under it, the solid pinned approval card, and the glass message bar. The scroll area is
// inset by both bars and fades out at each edge. Tap Menu to pin or unpin the card.
private struct GlassStage: View {
    enum Mode: Hashable { case talk, chat }
    @State private var mode: Mode = .chat
    @State private var draft = ""
    @State private var pinned = GalleryLaunch.showsPinnedCard
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(0..<3, id: \.self) { _ in thread }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .onAppear {
            if let offset = GalleryLaunch.scrollOffset { position.scrollTo(y: offset) }
        }
        .novaScrollEdgeFade()
        .novaHeaderBar {
            NovaGlassGroup {
                HStack {
                    RoundIconButton(.today, accessibilityLabel: "Today", style: .glass) {}
                    Spacer()
                    GlassSwitch([Mode.talk, .chat], selection: $mode) { $0 == .talk ? "Talk" : "Chat" }
                    Spacer()
                    RoundIconButton(.menu, accessibilityLabel: "Menu", style: .glass) {
                        withAnimation(Theme.Motion.standard) { pinned.toggle() }
                    }
                }
            }
        }
        .novaMessageBar(isPinned: pinned) {
            ApprovalCard(label: "Needs your tap", pinned: true, primary: "Approve", secondary: "Skip",
                         onPrimary: {}, onSecondary: {}) {
                Text("Reminder to Sam's family for tomorrow at 7:30 PM.")
                    .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                    .foregroundStyle(Theme.textPrimary)
            }
        } bar: {
            NovaGlassGroup {
                GlassInputBar {
                    TextField("", text: $draft,
                              prompt: Text("Message Nova").foregroundStyle(Theme.textMuted))
                        .novaText(Theme.TypeSize.body)
                        .foregroundStyle(Theme.textPrimary)
                    RoundIconButton(.send, accessibilityLabel: "Send", style: .prominent) {}
                }
            }
        }
    }

    // Made up conversation, bright enough in places for the glass to bend
    private var thread: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Today, 6:13 PM")
                .novaText(Theme.TypeSize.label)
                .foregroundStyle(Theme.textMuted)
                .frame(maxWidth: .infinity)
            Text("What's on my list today?")
                .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Theme.surfaceRaised,
                            in: UnevenRoundedRectangle(topLeadingRadius: Theme.Radius.bubble,
                                                       bottomLeadingRadius: Theme.Radius.bubble,
                                                       bottomTrailingRadius: Theme.Radius.bubbleTail,
                                                       topTrailingRadius: Theme.Radius.bubble))
                .frame(maxWidth: .infinity, alignment: .trailing)
            HStack(alignment: .top, spacing: Theme.Space.gap) {
                LightBar(state: .marker).padding(.top, 9)
                Text("Three things left: Reading, Stretching, and Water the cactus. Reading is skipped for today.")
                    .novaBody()
                    .foregroundStyle(Theme.textPrimary)
            }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel("Schedule")
                    HStack(spacing: 12) {
                        Capsule().fill(Theme.accent).frame(width: 4, height: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Session with Alex").novaText(Theme.TypeSize.body)
                                .foregroundStyle(Theme.textPrimary)
                            Text("90 min on Zoom").novaCaption().foregroundStyle(Theme.textMuted)
                        }
                    }
                }
            }
            PillButtonPair {
                PillButton("Approve") {}
            } second: {
                PillButton("Skip", kind: .secondary) {}
            }
        }
    }
}

private struct GalleryScroll: View {
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    header
                    typeSection.id("type")
                    buttonSection.id("buttons")
                    cardSection.id("cards")
                    barSection.id("bars")
                }
                .padding(.horizontal, Theme.Space.margin)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                if let section = GalleryLaunch.section {
                    proxy.scrollTo(section, anchor: .top)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: Theme.Space.gap) {
            RoundIconButton(.back, accessibilityLabel: "Back") {}
            Text("Gallery")
                .novaDisplay(Theme.TypeSize.screenTitle)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(Theme.Pill.titleMinScale)
            Spacer()
            RoundIconButton(.today, accessibilityLabel: "Today") {}
            RoundIconButton(.menu, accessibilityLabel: "Menu") {}
        }
        .padding(.top, 8)
    }

    // MARK: Type and colour

    private var typeSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            SectionLabel("Type").padding(.top, 10)
            Text("Nova")
                .novaDisplay(Theme.TypeSize.wordmark)
                .foregroundStyle(Theme.textPrimary)
            Text("Good evening, Alex")
                .novaDisplay(Theme.TypeSize.talkLine)
                .foregroundStyle(Theme.textPrimary)
            Text("Approvals")
                .novaDisplay(Theme.TypeSize.screenTitle)
                .foregroundStyle(Theme.textPrimary)
            Text("Three things left: Reading, Stretching, and Water the cactus. Reading is skipped for today, so two are still open.")
                .novaBody()
                .foregroundStyle(Theme.textPrimary)
            Text("Card text at 15. Reminder to Jordan's family for tomorrow at 6:00 PM.")
                .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                .foregroundStyle(Theme.textSecondary)
            Text("Caption at 13, muted. Today, 6:13 PM")
                .novaCaption()
                .foregroundStyle(Theme.textMuted)
            SectionLabel("Label, uppercase, tracked")

            fontCheck
            swatches
        }
    }

    // Proof the bundled files registered under the names the code asks for
    private var fontCheck: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Theme.FontName.all, id: \.self) { name in
                    let loaded = UIFont(name: name, size: 12) != nil
                    HStack(spacing: 8) {
                        Image(systemName: loaded ? "checkmark" : Theme.warningSymbol)
                            .foregroundStyle(loaded ? Theme.accent : Theme.textPrimary)
                        Text("\(name) \(loaded ? "loaded" : "missing")")
                            .novaCaption()
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
    }

    private var swatches: some View {
        let colors: [(String, Color)] = [
            ("background", Theme.background), ("surface", Theme.surface),
            ("raised", Theme.surfaceRaised), ("selected", Theme.selected),
            ("border", Theme.border), ("ring", Theme.ring),
            ("muted", Theme.textMuted), ("secondary", Theme.textSecondary),
            ("primary", Theme.textPrimary), ("accent dim", Theme.accentDim),
            ("accent", Theme.accent), ("bright", Theme.accentBright),
        ]
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(colors, id: \.0) { name, color in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(color)
                        .frame(height: 36)
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border, lineWidth: 1))
                    Text(name)
                        .novaText(11)
                        .lineLimit(1)
                        .minimumScaleFactor(Theme.TypeSize.smallLabelMinScale)
                        .foregroundStyle(Theme.textMuted)
                }
            }
        }
    }

    // MARK: Buttons

    private var buttonSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            SectionLabel("Buttons").padding(.top, 18)
            PillButtonPair {
                PillButton("Approve") {}
            } second: {
                PillButton("Skip", kind: .secondary) {}
            }
            PillButton("Send all 3", size: .large) {}
            // Single buttons. At the largest sizes "Unlock with Face ID" below wraps at whole words;
            // these two still fit on one line
            PillButton("Yes, cancel it", kind: .secondary) {}
            PillButton("Skip for now", kind: .secondary) {}
            PillButton("Unlock with Face ID", size: .large) {}
            PillButtonPair {
                PillButton("Sending", kind: .primary) {}.disabled(true)
            } second: {
                PillButton("Close", kind: .secondary) {}
            }
            iconRow.id("icons")
        }
    }

    // The round buttons, matte and on glass, with their light outline glyphs
    private var iconRow: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            HStack(spacing: Theme.Space.gap) {
                RoundIconButton(.today, accessibilityLabel: "Today") {}
                RoundIconButton(.menu, accessibilityLabel: "Menu") {}
                RoundIconButton(.back, accessibilityLabel: "Back") {}
                RoundIconButton(.send, accessibilityLabel: "Send", style: .prominent) {}
            }
            NovaGlassGroup {
                HStack(spacing: Theme.Space.gap) {
                    RoundIconButton(.today, accessibilityLabel: "Today", style: .glass) {}
                    RoundIconButton(.menu, accessibilityLabel: "Menu", style: .glass) {}
                    RoundIconButton(.back, accessibilityLabel: "Back", style: .glass) {}
                }
            }
            .padding(Theme.Space.gap)
            .background(Theme.accentDim, in: Capsule())
        }
    }

    // MARK: Cards

    private var cardSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            SectionLabel("Waiting on you").padding(.top, 18)
            ApprovalCard(label: "Needs your tap", primary: "Approve", secondary: "Skip",
                         onPrimary: {}, onSecondary: {}) {
                Text("Reminder to Alex's family for tomorrow at 4:15 PM.")
                    .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                    .foregroundStyle(Theme.textPrimary)
                Text("Hey Alex, just a reminder that your session is tomorrow at 4:15. Let me know if anything comes up!")
                    .novaText(14, lineHeight: Theme.LineHeight.card)
                    .foregroundStyle(Theme.textMuted)
            }

            SectionLabel("Nova").padding(.top, 10)
            Card(padding: 0) {
                VStack(spacing: 0) {
                    row("Approvals", "1 waiting")
                    Rectangle().fill(Theme.hairline).frame(height: Theme.Size.hairline)
                        .padding(.horizontal, Theme.Space.cardPadding)
                    row("Memory", "What Nova knows about you")
                }
            }

            Card {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel("Card")
                    Text("A plain card on the surface colour, radius 20.")
                        .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                        .foregroundStyle(Theme.textPrimary)
                }
            }

            // A failure is said in words with the warning symbol, never in red
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: Theme.warningSymbol)
                Text("Could not refresh. Try again in a moment.")
                    .novaText(Theme.TypeSize.card)
            }
            .foregroundStyle(Theme.textPrimary)
        }
    }

    private func row(_ title: String, _ caption: String) -> some View {
        HStack(spacing: Theme.Space.gap) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).novaText(Theme.TypeSize.body).foregroundStyle(Theme.textPrimary)
                Text(caption).novaCaption().foregroundStyle(Theme.textMuted)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(Theme.ring)
        }
        .padding(.horizontal, Theme.Space.cardPadding)
        .frame(minHeight: 60)
    }

    // MARK: Light bar

    private var barSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            SectionLabel("Light bar").padding(.top, 18)
            ForEach([LightBarState.ready, .listening, .thinking, .speaking, .asleep], id: \.self) { state in
                VStack(spacing: 4) {
                    LightBar(state: state, level: GalleryLaunch.level)
                        .frame(width: Theme.Bar.glowWidth, height: LightBar.frameHeight)
                    SectionLabel("\(state)", tint: Theme.accent)
                }
                .frame(maxWidth: .infinity)
            }

            SectionLabel("Marker").padding(.top, 10)
            HStack(alignment: .top, spacing: Theme.Space.gap) {
                LightBar(state: .marker)
                    .padding(.top, 9)
                Text("Three things left: Reading, Stretching, and Water the cactus.")
                    .novaBody()
                    .foregroundStyle(Theme.textPrimary)
            }
        }
    }
}
#endif
