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
        // How far a small one line label (a swatch name) may shrink rather than break a word
        static let smallLabelMinScale: CGFloat = 0.5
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

    // Pill buttons
    enum Pill {
        static let horizontalPadding: CGFloat = 20
        static let verticalPadding: CGFloat   = 10
        // How far a title may shrink to stay on one line rather than break inside a word
        static let titleMinScale: CGFloat     = 0.7
        // A button on its own may wrap its title onto this many lines, at whole words only
        static let soloTitleLines: Int        = 2
        // How many halvings the search for a title's narrowest wrapping width may take
        static let fitSteps: Int              = 12
        // From this text size a pair of buttons always stacks, one full width button per row
        static let pairStacksAt: DynamicTypeSize = .accessibility1
        static let pressedOpacity: Double     = 0.8
        static let pressedScale: CGFloat      = 0.98
        static let disabledOpacity: Double    = 0.4
    }

    // Rows and blocks on Menu and Today, from More2 and Today2
    enum Rows {
        // A Menu row inside a card group, with its title and caption
        static let menu: CGFloat           = 60
        static let separatorInset: CGFloat = 16
        static let chevron: CGFloat        = 18
        static let chevronStroke: CGFloat  = 1.5
        // The week strip: one cell a day
        static let weekCell: CGFloat       = 60
        static let weekRadius: CGFloat     = 16
        static let weekGap: CGFloat        = 4
        // The strip stops growing its text here, so seven cells always fit across the screen
        static let weekMaxTextSize: DynamicTypeSize = .xxxLarge
        // A schedule block: the time column, then a card with a stripe down its edge
        static let timeColumn: CGFloat     = 58
        static let timeGap: CGFloat        = 14
        static let eventRadius: CGFloat    = 16
        static let eventPadding: CGFloat   = 14
        static let eventPaddingV: CGFloat  = 12
        static let stripe: CGFloat         = 4
        static let stripeRadius: CGFloat   = 2
        // A task row and its circle
        static let task: CGFloat           = 48
        static let taskCircle: CGFloat     = 24
        static let taskRing: CGFloat       = 1.5
        static let taskGap: CGFloat        = 14
        static let taskCheck: CGFloat      = 14
        // The week strip sits this far under the title row
        static let stripTop: CGFloat       = 20
        // A shaped placeholder row on the first load of a launch
        static let placeholderRows         = 3
        static let placeholderLine: CGFloat = 14
        static let placeholderOpacity: Double = 0.7
    }

    // Glass controls floating over content
    enum Glass {
        // The Talk and Chat switch
        static let segmentWidth: CGFloat   = 72
        static let segmentPill: CGFloat    = 36
        static let switchInset: CGFloat    = 4
        static let segmentGap: CGFloat     = 2
        // How far a segment title may shrink before it would spill at large text sizes
        static let titleMinScale: CGFloat  = 0.7
        // The switch stops growing its labels here, so both keep clear padding in their segment
        static let switchMaxTextSize: DynamicTypeSize = .xxLarge
        // The input bar around the text field and send button
        static let inputLeading: CGFloat   = 20
        static let inputTrailing: CGFloat  = 6
        static let inputVertical: CGFloat  = 5
        // Space between the header and the screen edge, and under the message bar
        static let headerTop: CGFloat      = 4
        static let headerBottom: CGFloat   = 8
        static let barBottom: CGFloat      = 8
        // Scroll edge fades: content is clear at a bar's edge and fully shown this far inside the
        // scroll area; the content gets the same margin, so nothing at rest is dimmed
        static let edgeFade: CGFloat       = 32
        // A screen whose first row should sit close under its header (Today) gets this small top
        // margin instead; its top fade then ramps in with the scroll, from nothing at rest to
        // full over edgeFade points of scrolling, so nothing is dimmed at rest
        static let todayTopMargin: CGFloat = 8
    }

    // Glyphs on the round buttons: light outline, as drawn in the mockups
    enum Icon {
        static let weight: Font.Weight = .light
        static let back   = "chevron.left"
        static let send   = "arrow.up"
        // Drawn glyphs use the mockup SVG's 24 point box and 1.5 stroke, scaled to the symbol size
        static let box: CGFloat         = 24
        static let stroke: CGFloat      = 1.5
        // The staggered menu glyph (M5 8h14 M5 12h14 M5 16h9): two long lines and a short one,
        // left aligned
        static let menuLeft: CGFloat    = 5
        static let menuLong: CGFloat    = 14
        static let menuShort: CGFloat   = 9
        static let menuRows: [CGFloat]  = [8, 12, 16]
        // The outline calendar for Today, from the mockup's SVG in the same 24 point box:
        // rect x4 y5 16x15 radius 3, a line at y10, and two rings at x9 and x15 from y3 to y6.
        // SF Symbols' calendar has a filled grid of dates, so it is drawn instead.
        static let calendarBody = CGRect(x: 4, y: 5, width: 16, height: 15)
        static let calendarRadius: CGFloat = 3
        static let calendarRule: CGFloat   = 10
        static let calendarRings: [CGFloat] = [9, 15]
        static let calendarRingTop: CGFloat = 3
        static let calendarRingBottom: CGFloat = 6
    }

    // The light bar, the same object as the bar on the desk enclosure
    enum Bar {
        static let width: CGFloat          = 230
        static let height: CGFloat         = 10
        static let markerWidth: CGFloat    = 18
        static let markerHeight: CGFloat   = 4
        // The glow the bar carries as it leaves Talk, easing to the marker's on arrival
        static let travelGlowRadius: CGFloat = 14
        // The part of the trip over which the live bar fades into the travelling one
        static let travelHandover: CGFloat = 0.15
        // The soft light the bar throws behind itself
        static let glowWidth: CGFloat      = 280
        static let glowHeight: CGFloat     = 70
        // The faint voice bars under it, like a reflection on the desk
        static let reflectionGap: CGFloat  = 16
        static let reflectionHeights: [CGFloat] = [8, 14, 22, 30, 20, 28, 16, 10, 18, 26, 12]
        static let reflectionWidth: CGFloat   = 3
        static let reflectionSpacing: CGFloat = 7
        static let reflectionOpacity: Double  = 0.3
        // A reflection bar at rest, as a fraction of its height; and with Reduce Motion on
        static let reflectionRest: CGFloat  = 0.25
        static let reflectionStill: CGFloat = 0.6

        // The soft light behind the bar: its brightness at the centre, and where it fades out
        // (as a fraction of the ellipse's size)
        static let haloCenterOpacity: Double = 0.55
        static let haloReach: CGFloat = 0.5
        // A tighter second glow inside the wide one, so the core reads as lit
        static let coreGlowOpacity: Double = 0.6
        static let coreGlowRadius: CGFloat = 1.0 / 3

        // The thinking light: its width as a fraction of the bar, how often it repeats (every
        // two bar widths, like the mockup's gradient), and where it rests under Reduce Motion
        static let sweepWidth: CGFloat  = 0.6
        static let sweepRepeat: CGFloat = 2
        static let sweepStill: CGFloat  = 0.5
        // The ready breath held halfway under Reduce Motion
        static let breathStill: CGFloat = 0.5

        // The level follows a voice up quickly and falls back slowly, like a level meter
        static let levelRise: CGFloat = 0.45
        static let levelFall: CGFloat = 0.12

        // The chat marker's glow
        static let markerGlowRadius: CGFloat  = 5
        static let markerGlowOpacity: Double  = 0.7
        static let markerCoreRadius: CGFloat  = 2
        static let markerCoreOpacity: Double  = 0.4

        // What each state looks like. A range runs from the bar at rest (or silent) to the bar
        // at the top of its breath (or loudest). An inward look runs its width and halo the other
        // way: louder pulls the bar in toward its centre (his voice going in), where an outward
        // one grows with the level (hers coming out).
        struct Look {
            var scaleX: ClosedRange<CGFloat> = 1...1
            var scaleY: ClosedRange<CGFloat> = 1...1
            var opacity: ClosedRange<Double> = 1...1
            var glowRadius: CGFloat
            var glowOpacity: Double
            var halo: ClosedRange<Double> = 0...0
            var haloScale: ClosedRange<CGFloat> = 1...1
            var inward = false
        }
        static let ready = Look(scaleX: 0.90...0.96, opacity: 0.55...0.8,
                                glowRadius: 5, glowOpacity: 0.4, halo: 0.25...0.25)
        // His voice pulls the bar in and draws its halo close; hers pushes both outward, brighter
        static let listening = Look(scaleX: 0.8...1, scaleY: 1...1.25, glowRadius: 9, glowOpacity: 0.75,
                                    halo: 0.4...0.7, haloScale: 0.8...1, inward: true)
        static let thinking = Look(glowRadius: 7, glowOpacity: 0.5, halo: 0.35...0.35)
        static let speaking = Look(scaleX: 1...1.2, scaleY: 1...1.6, glowRadius: 18, glowOpacity: 1,
                                   halo: 0.7...1, haloScale: 1...1.4)
        // The waveform under the bar: one bar per sample of the level, newest on the right,
        // taken this often
        static let waveformInterval: Double = 0.06
        static let asleep = Look(glowRadius: 3, glowOpacity: 0.25)
        // Lit by the unlock (Unlock2): the bright bar, the mockup's 24 point glow at 0.9 and its
        // full halo, held still until it settles into Ready
        static let lit = Look(glowRadius: 24, glowOpacity: 0.9, halo: 1...1)
    }

    // MARK: Unlock

    // The desk enclosure the bar sits in before Face ID (Unlock2). It is centred on the bar, which
    // is in Talk's own slot, so the bar never moves when Home takes over.
    enum Unlock {
        static let enclosureWidth: CGFloat  = 300
        static let enclosureHeight: CGFloat = 170
        static let enclosureRadius: CGFloat = 30
        // The mockup's 170 degree gradient: lit from the top, dark at the base
        static let enclosureTop     = Color(hex: 0x2A2E33)
        static let enclosureMiddle  = Color(hex: 0x1A1D21)
        static let enclosureBottom  = Color(hex: 0x101214)
        static let enclosureMiddleStop: CGFloat = 0.45
        // A hairline of light along the top edge and a dark one along the base
        static let edgeLightOpacity: Double = 0.10
        static let edgeShadeOpacity: Double = 0.5
        static let edgeShadeWidth: CGFloat  = 2
        // The shadow it casts below itself, and the soft pool on the desk under it
        static let dropRadius: CGFloat      = 30
        static let dropOffset: CGFloat      = 30
        static let dropOpacity: Double      = 0.6
        static let floorWidth: CGFloat      = 270
        static let floorHeight: CGFloat     = 26
        static let floorGap: CGFloat        = 16
        static let floorOpacity: Double     = 0.7
        // How far the lock screen's controls sit from the bottom, and the space between them
        static let controlsBottom: CGFloat  = 40
        // Room above them when they have to scroll, below the wordmark at its largest
        static let controlsTop: CGFloat     = 44
        static let controlsGap: CGFloat     = 14
        static let controlsSide: CGFloat    = 24
        // The status line under the wordmark and under the greeting
        static let statusGap: CGFloat       = 8
    }

    // MARK: Approvals

    // Cards that wait on his tap: in Approvals, the review screen, and pinned in Talk and Chat
    enum Decision {
        // How long a settled card keeps its status line before it moves to Earlier
        static let dwell: Double = 1.6
        // The pinned card shows this many lines of the words, then the rest is one tap away
        static let pinnedLines = 2
        // The drafts in the review screen show this many lines before they scroll inside
        static let draftLines = 6
        // The glyph beside a settled status line, and the round chip behind Earlier's tick
        static let tick = "checkmark"
        static let chip: CGFloat = 24
        static let chipSymbol: CGFloat = 14
        // The card's status line height holds while it swaps from buttons to words
        static let statusMinHeight: CGFloat = 46
        // The pinned card stops growing its text here, so it stays clear of Talk's words
        static let pinnedMaxTextSize: DynamicTypeSize = .accessibility2
        // From here the pinned card in Talk is a label and one button into Approvals
        static let compactFrom: DynamicTypeSize = .accessibility1
        // A Hevy card's before and after scrolls inside the card past this height (scaled with
        // the text), so the buttons stay near
        static let diffMaxHeight: CGFloat = 320
        // ...and never past this share of the page's height, whatever the text size, so the page
        // around it (and Approve and Skip) can always be swiped to
        static let diffViewportShare: CGFloat = 0.45
        // The listing's text: the one monospaced text in the app, because it is a diff
        static let diffSize: CGFloat = 13
    }

    // MARK: Nightly review

    // The live progress bar (Night2): a 6 point track with a cyan fill and a soft glow
    enum Night {
        static let barHeight: CGFloat = 6
        static let glowRadius: CGFloat = 5
        static let glowOpacity: Double = 0.6
    }

    // MARK: Chat

    // The thread's layout (Chat2)
    enum Chat {
        // The thread's sides, as in the mockup
        static let sideInset: CGFloat = 20
        static let rowSpacing: CGFloat = 18
        static let bubbleMaxWidth: CGFloat = 270
        static let bubblePaddingH: CGFloat = 16
        static let bubblePaddingV: CGFloat = 12
        // The mark column: the mark, then this gap, then the text
        static let markerGap: CGFloat = 12
        // Puts the mark level with the middle of the first line of body text
        static let markerTop: CGFloat = 10
        // Where every line of message text starts, right of the mark column. The bar travels
        // down the column left of it.
        static let textLeading: CGFloat = sideInset + Bar.markerWidth + markerGap
        // A pause this long between messages starts a new group under its own timestamp
        static let groupGap: TimeInterval = 30 * 60
        // A reply slower than this shows how long it has been
        static let clockDelay: TimeInterval = 3
        // Send with nothing to send
        static let sendDisabledOpacity: Double = 0.35
        // How near the bottom still counts as reading the newest message
        static let followSlack: CGFloat = 60
    }

    // MARK: Talk

    // The timings of a spoken turn, and the one place to tune them
    enum Talk {
        // No words at all for this long after listening starts returns Talk to Ready (T6)
        static let idleTimeout: Double = 8
        // A pause this long after his last words ends his turn
        static let endOfSpeech: Double = 1.2
        // How long the note about an earlier request stays up
        static let noteDuration: Double = 4
        // How long a press counts as the long press that stops everything (T5)
        static let longPress: Double = 0.5
        // Space between the bar and the words below it
        static let barToText: CGFloat = 44
        // The band above the hint kept for the pinned "Needs your tap" card, always, so the card
        // fades in and out in place and nothing else moves. It is the height of the card with
        // its label, two lines and its buttons side by side at the default text size; a larger
        // text size grows the card upward from the hint.
        static let pinnedReserve: CGFloat = 168
        // Where the top of the bar's frame sits, as a fraction of the Talk area's height, so the
        // words have room under it at every text size
        static let barHeightFraction: CGFloat = 0.2
        // Talk's words keep the mockup's 28 point sides
        static let sideInset: CGFloat = 28
        static let hintBottom: CGFloat = 16
        // His live words show at most this many lines (the newest); his words while she works
        // at most this many; her subtitles this many lines at a time
        static let liveLines = 3
        static let settledLines = 2
        static let captionLines = 2
        // Lines are broken a little short of the full width, so the view never wraps a caption
        // the breaker measured as fitting onto a third line
        static let wrapSafety: CGFloat = 0.94
        // His words while she works, dimmed below the live words
        static let settledOpacity: Double = 0.6
        // How often the subtitles check her voice's progress
        static let captionRefresh: Double = 0.1
        // Her speaking rate in characters a second, the stand in until her voice's length is
        // known (ElevenLabs at its default pace)
        static let speechRate: Double = 15
        // Room for the hint at the bottom, so a hint appearing never moves anything
        static let hintHeight: CGFloat = 20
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
        // Chat to Talk is the exact reverse in time: the same curve played backwards, ending
        // where the forward run's last fade ends, so the bar leaves the marker slot only once
        // Chat has faded out
        static let barReturnDelay: Double = chatRevealDelay + chatFadeDuration - barTravelDuration
        static let barReturn = Animation.timingCurve(0.7, 0, 0.7, 0.2, duration: barTravelDuration)
            .delay(barReturnDelay)
        // Talk's words fading in and out at their spot, and a subtitle giving way to the next
        static let talkWords = Animation.easeInOut(duration: 0.3)
        static let caption = Animation.easeInOut(duration: 0.25)
        // A switch mid flight: the same curves, for only the distance left
        static func barRemaining(_ duration: Double) -> Animation {
            .timingCurve(0.3, 0.8, 0.3, 1, duration: max(duration, 0.01))
        }
        static func barReturnRemaining(_ duration: Double) -> Animation {
            .timingCurve(0.7, 0, 0.7, 0.2, duration: max(duration, 0.01)).delay(barReturnDelay)
        }
        // One side of Talk and Chat fading, ease in out
        static func sideFade(duration: Double, delay: Double) -> Animation {
            .easeInOut(duration: duration).delay(delay)
        }
        // The side leaving when a switch comes mid flight
        static let interruptedHide: Double = 0.12
        // Below this opacity a line is a ghost, not something to read
        static let readableOpacity: CGFloat = 0.15

        // Talk and Chat crossfade. The incoming side waits, so the bar leads.
        static let chatRevealDelay: Double = 0.35
        static let talkRevealDelay: Double = 0.4
        static let chatFadeDuration: Double = 0.35
        static let talkFadeDuration: Double = 0.3
        static let chatReveal = Animation.easeInOut(duration: chatFadeDuration).delay(chatRevealDelay)
        static let talkReveal = Animation.easeInOut(duration: talkFadeDuration).delay(talkRevealDelay)
        static let contentHide = Animation.easeInOut(duration: talkFadeDuration)
        // How long after a switch everything has arrived; a switch sooner reverses mid flight
        static let switchSettles: Double = chatRevealDelay + chatFadeDuration
        // Each side leaves on the mirror of its own arrival
        static let talkHide = Animation.easeInOut(duration: talkFadeDuration)
        static let chatHide = Animation.easeInOut(duration: chatFadeDuration)
        // The switch pill sliding under Talk or Chat
        static let switchPillDuration: Double = 0.45
        static let switchPill = Animation.timingCurve(0.3, 0.8, 0.3, 1, duration: switchPillDuration)

        // Unlock (plan 7.7): the bar lights, then the enclosure fades and grows while the bar
        // stays put, then the header, greeting and status line arrive. Every value is counted
        // from the moment Face ID or the password succeeds. The spec puts the header at "about
        // 1300 ms", but the enclosure is still fading until 1400 ms (500 + 900), and the greeting
        // must appear only once it has gone (mockup correction, Nov 29), so Home starts at the end
        // of the fade.
        static let unlockLightDuration: Double     = 0.6
        static let unlockEnclosureDelay: Double    = 0.5
        static let unlockEnclosureFade: Double     = 0.9
        static let unlockEnclosureGrow: Double     = 1.2
        static let unlockEnclosureScale: CGFloat   = 1.25
        static let unlockHeaderDelay: Double       = unlockEnclosureDelay + unlockEnclosureFade
        static let unlockHeaderFade: Double        = 0.7
        // The lock screen's own controls (the wordmark, Face ID, the password) leave as it starts
        static let unlockControlsFade: Double      = 0.4
        static let unlockControlsHide = Animation.timingCurve(UnlockTimeline.ease.x1, UnlockTimeline.ease.y1,
                                                              UnlockTimeline.ease.x2, UnlockTimeline.ease.y2,
                                                              duration: unlockControlsFade)
        static let unlockTimeline = UnlockTimeline(light: unlockLightDuration,
                                                   enclosureDelay: unlockEnclosureDelay,
                                                   enclosureFade: unlockEnclosureFade,
                                                   enclosureGrow: unlockEnclosureGrow,
                                                   growScale: unlockEnclosureScale,
                                                   homeDelay: unlockHeaderDelay,
                                                   homeFade: unlockHeaderFade)
        // With Reduce Motion: the same order as crossfades, one after the other, nothing grows
        static let unlockReducedTimeline = UnlockTimeline(light: crossfadeDuration,
                                                          enclosureDelay: crossfadeDuration,
                                                          enclosureFade: crossfadeDuration,
                                                          enclosureGrow: 0, growScale: 1,
                                                          homeDelay: 2 * crossfadeDuration,
                                                          homeFade: crossfadeDuration)
        static func unlockTimeline(reduced: Bool) -> UnlockTimeline {
            reduced ? unlockReducedTimeline : unlockTimeline
        }
        // Home arriving, on the timeline's own curve, so what SwiftUI draws is what the timeline
        // (and the debug recorder) says
        static func unlockHome(_ line: UnlockTimeline) -> Animation {
            .timingCurve(UnlockTimeline.ease.x1, UnlockTimeline.ease.y1,
                         UnlockTimeline.ease.x2, UnlockTimeline.ease.y2, duration: line.homeFade)
        }

        // One full cycle of each light bar loop
        // Listening and speaking follow the live audio level instead of the mockup's loops
        static let readyPeriod: Double     = 4
        static let thinkingPeriod: Double  = 1.1

        // The bar changing from one state to the next (its colour and glow)
        static let barStateChange = Animation.easeInOut(duration: 0.4)
        // With Reduce Motion on, every change is a plain crossfade of this length
        static let crossfadeDuration: Double = 0.3
        static let crossfade = Animation.easeInOut(duration: crossfadeDuration)
        // The bar's step with Reduce Motion: linear, so its two halves match the fades' halves
        static let reducedBar = Animation.linear(duration: crossfadeDuration)
        // Switching Talk and Chat with Reduce Motion: half the crossfade out, then half in
        static func reducedStep(after: Bool) -> Animation {
            .easeInOut(duration: crossfadeDuration / 2).delay(after ? crossfadeDuration / 2 : 0)
        }
        // Pressed buttons
        static let press = quick
    }
}

// Reduce Motion as the unlock, the bar and the home shell read it: the system setting, or in a
// debug build the launch argument -novaReduceMotion, so the UI tests and the recordings can take
// the Reduce Motion path without changing the simulator's settings. A Release build reads the
// system setting alone.
enum MotionPreference {
    static func reduced(_ system: Bool) -> Bool {
        #if DEBUG
        return system || forced
        #else
        return system
        #endif
    }

    #if DEBUG
    static let forced = ProcessInfo.processInfo.arguments.contains("-novaReduceMotion")
    #endif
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
