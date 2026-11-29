import SwiftUI

// Every visual value the app uses, from docs/design/NOVA_DESIGN_SPEC.md (direction D). Views read
// these names and never write a colour, size or timing of their own.
enum Theme {

    // MARK: Colour

    // Graphite, not pure black, so the lit bar and its glow read as light on a surface
    static let background         = Color(hex: 0x0A0C0E)
    static let surface            = Color(hex: 0x15181B)
    // The user's chat bubble
    static let surfaceRaised      = Color(hex: 0x1B2024)
    // The chosen segment of a switch, the chosen chip
    static let selected           = Color(hex: 0x22272C)
    static let hairline           = Color(hex: 0x22272C)
    // Outline of secondary buttons, chips and text fields
    static let border             = Color(hex: 0x2C3238)
    // Chevrons and the ring of an unticked task
    static let ring               = Color(hex: 0x4A525A)

    static let textPrimary        = Color(hex: 0xF4F5F6)
    static let textSecondary      = Color(hex: 0xD5DADF)
    static let textMuted          = Color(hex: 0x9AA3AC)

    // One cyan for the whole app. Done is cyan too; a failure is said in words, with
    // Theme.warningSymbol in textPrimary, never in a colour of its own.
    static let accent             = Color(hex: 0x5EE6FF)
    // The lit bar while Nova listens or speaks
    static let accentBright       = Color(hex: 0x9AF1FF)
    // The bar asleep, and the dim body of the bar while she thinks
    static let accentDim          = Color(hex: 0x1F6E7C)
    // The light that sweeps along the bar while she thinks
    static let accentHighlight    = Color(hex: 0xE8FBFF)
    // Text and glyphs drawn on a filled accent button
    static let onAccent           = Color(hex: 0x0A0C0E)

    // A request waiting on his tap
    static let approvalBackground = Color(hex: 0x0D1416)
    static let approvalBorder     = accent.opacity(0.55)

    // The symbol shown beside a failure, in textPrimary
    static let warningSymbol      = "exclamationmark.triangle"

    // MARK: Older names

    // The views from before direction D still use these. They point into the new palette so
    // those screens keep working until a later piece restyles them; new code does not use them.
    static let listening          = accent
    static let thinking           = accent
    static let speaking           = accentBright
    static let alert              = textPrimary
    static let done               = accent
    static let accentGlow         = accent.opacity(0.28)

    // MARK: Type

    // PostScript names of the bundled fonts (Nova/Fonts, registered under UIAppFonts)
    enum FontName {
        static let display        = "SpaceGrotesk-Medium"
        static let regular        = "Inter-Regular"
        static let medium         = "Inter-Medium"
        static let semibold       = "Inter-SemiBold"
        static let all            = [display, regular, medium, semibold]
    }

    // Point sizes at the default text size. Every one grows with Dynamic Type.
    enum TypeSize {
        static let wordmark: CGFloat    = 34   // Space Grotesk
        static let talkLine: CGFloat    = 30   // Space Grotesk
        static let screenTitle: CGFloat = 26   // Space Grotesk
        static let lead: CGFloat        = 17   // the line under the Talk line
        static let body: CGFloat        = 16
        static let card: CGFloat        = 15
        static let button: CGFloat      = 15
        static let buttonLarge: CGFloat = 16
        static let control: CGFloat     = 14   // switch segments, small text buttons
        static let caption: CGFloat     = 13
        static let label: CGFloat       = 12   // semibold, uppercase, tracked
    }

    // Line height as a multiple of the font size, the way the mockups give it
    enum LineHeight {
        static let body: CGFloat   = 1.55
        static let bubble: CGFloat = 1.4
        static let card: CGFloat   = 1.45
        static let title: CGFloat  = 1.2
    }

    // Tracking as a fraction of the font size (CSS em)
    enum Tracking {
        static let label: CGFloat = 0.08
        static let title: CGFloat = -0.01
    }

    // MARK: Layout

    enum Space {
        static let margin: CGFloat    = 16
        static let gap: CGFloat       = 12
        static let cardPadding: CGFloat = 16
        static let buttonGap: CGFloat = 10
    }

    enum Radius {
        static let card: CGFloat       = 20
        static let field: CGFloat      = 14
        static let bubble: CGFloat     = 20
        // The corner of the user's bubble nearest the input, bottom right
        static let bubbleTail: CGFloat = 6
    }

    enum Size {
        static let minTouch: CGFloat    = 44
        static let iconButton: CGFloat  = 44
        static let iconSymbol: CGFloat  = 20
        static let button: CGFloat      = 46
        static let buttonLarge: CGFloat = 54
        static let hairline: CGFloat    = 1
    }

    // The light bar, the same object as the bar on the desk enclosure
    enum Bar {
        static let width: CGFloat          = 230
        static let height: CGFloat         = 10
        static let markerWidth: CGFloat    = 18
        static let markerHeight: CGFloat   = 4
        // The soft light the bar throws behind itself
        static let glowWidth: CGFloat      = 280
        static let glowHeight: CGFloat     = 70
        // The faint voice bars under it, like a reflection on the desk
        static let reflectionGap: CGFloat  = 16
        static let reflectionHeights: [CGFloat] = [8, 14, 22, 30, 20, 28, 16, 10, 18, 26, 12]
        static let reflectionWidth: CGFloat   = 3
        static let reflectionSpacing: CGFloat = 7
        static let reflectionOpacity: Double  = 0.3
    }

    // MARK: Motion

    // Every animation in the app comes from here. A view never writes its own duration or spring.
    enum Motion {
        // Springs, for anything a tap or a finger starts. A second tap mid flight retargets.
        static let quick    = Animation.spring(response: 0.25, dampingFraction: 0.9)
        static let standard = Animation.spring(response: 0.4, dampingFraction: 0.86)
        static let slow     = Animation.spring(response: 0.6, dampingFraction: 0.9)

        // The bar travelling between Talk and the newest Nova message
        static let barTravelDuration: Double = 0.65
        static let bar = Animation.timingCurve(0.3, 0.8, 0.3, 1, duration: barTravelDuration)

        // Talk and Chat crossfade. The incoming side waits, so the bar leads.
        static let chatRevealDelay: Double = 0.35
        static let talkRevealDelay: Double = 0.4
        static let chatFadeDuration: Double = 0.35
        static let talkFadeDuration: Double = 0.3
        static let chatReveal = Animation.easeInOut(duration: chatFadeDuration).delay(chatRevealDelay)
        static let talkReveal = Animation.easeInOut(duration: talkFadeDuration).delay(talkRevealDelay)
        static let contentHide = Animation.easeInOut(duration: talkFadeDuration)
        // The switch pill sliding under Talk or Chat
        static let switchPillDuration: Double = 0.45
        static let switchPill = Animation.timingCurve(0.3, 0.8, 0.3, 1, duration: switchPillDuration)

        // Unlock: the bar lights, then the enclosure fades and grows while the bar stays put,
        // then the header and greeting arrive
        static let unlockLightDuration: Double     = 0.6
        static let unlockEnclosureDelay: Double    = 0.5
        static let unlockEnclosureFade: Double     = 0.9
        static let unlockEnclosureGrow: Double     = 1.2
        static let unlockEnclosureScale: CGFloat   = 1.25
        static let unlockHeaderDelay: Double       = 1.3
        static let unlockHeaderFade: Double        = 0.7
        static let unlockLight     = Animation.easeInOut(duration: unlockLightDuration)
        static let unlockEnclosure = Animation.easeInOut(duration: unlockEnclosureFade).delay(unlockEnclosureDelay)
        static let unlockGrow      = Animation.easeInOut(duration: unlockEnclosureGrow).delay(unlockEnclosureDelay)
        static let unlockHeader    = Animation.easeInOut(duration: unlockHeaderFade).delay(unlockHeaderDelay)

        // One full cycle of each light bar loop
        static let readyPeriod: Double     = 4
        static let listeningPeriod: Double = 0.9
        static let thinkingPeriod: Double  = 1.1
        static let speakingPeriod: Double  = 1.3

        // The bar changing from one state to the next (its colour and glow)
        static let barStateChange = Animation.easeInOut(duration: 0.4)
        // With Reduce Motion on, every change is a plain crossfade of this length
        static let crossfade = Animation.easeInOut(duration: 0.3)
        // Pressed buttons
        static let press = quick
    }
}

extension Color {
    // 0xRRGGBB, in sRGB, so the values match the mockups exactly
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}
