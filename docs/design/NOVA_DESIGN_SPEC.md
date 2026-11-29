# Nova redesign spec (direction D)

Approved by Lethanial on Nov 28 2026 from canvas mockups. The HTML files in mockups/ are the visual source of truth: open them for exact layout, copy and inline style values. They are mockups, not code to port; build native SwiftUI.

## Structure

- No tab bar. The app opens on Talk after Face ID.
- Header on Talk and Chat: Today button (top left), a Talk / Chat segmented switch (center), Menu button (top right).
- Today (Today2): week strip, schedule blocks, tasks.
- Menu (More2): Chats list with New chat, then Approvals, Memory, Lists, Sessions, Settings.
- Settings (Settings2): four groups: You, Nova, Connections, System. "Talk opens first" lives under Voice.
- Sub screens use a round back button and a large title.

## Tokens

| Token | Value |
| --- | --- |
| background | #0A0C0E |
| surface | #15181B |
| surface raised (user bubble) | #1B2024 |
| selected | #22272C |
| hairline | #22272C, borders #2C3238 |
| text primary | #F4F5F6 |
| text secondary | #D5DADF |
| text muted | #9AA3AC |
| accent | #5EE6FF |
| accent bright (lit bar) | #9AF1FF |
| accent dim (bar asleep) | #1F6E7C |
| approval card | background #0D1416, 1 px border accent at 55 percent |
| on accent | #0A0C0E |

Type: Space Grotesk Medium for titles (34 wordmark, 30 Talk line, 26 screen title). Inter for everything else: body 16 with 1.55 line height, 15 for card text, 13 muted captions, labels 12 semibold uppercase with 0.08em tracking. Bundle both fonts (both are OFL). No monospace anywhere.

Shape: cards radius 20, buttons are full pills (46 high, large primary 54), round icon buttons 44, user bubble 20 with a 6 corner bottom right. Screen margin 16, gaps 12. Minimum touch target 44.

Buttons: primary is accent fill with dark text; secondary is a 1 px #2C3238 outline. Approve is always the cyan primary, never green.

Icons: SF Symbols, regular or light weight, monochrome. No filled multicolor icons.

System parts (sheets, alerts, keyboard) keep the iOS 26 default Liquid Glass look; do not paint over them.

## Liquid Glass on floating controls (added Nov 28)

- Anything that floats over content uses the native iOS 26 glass: `glassEffect` and the system glass button styles, inside a `GlassEffectContainer` where controls sit together. That covers the Today and Menu buttons, the Talk and Chat switch, the message bar and round back buttons, and nothing else.
- The switch's selected segment is neutral, not cyan: the selected surface color (#22272C) with primary text, in glass and in the matte fallback, as in the mockup. Cyan fill is only for primary actions (Approve, Send, Send all).
- The pinned "Needs your tap" card is never glass. It is the solid approval card from the tokens. The scroll area ends above it (inset by the card's height), so nothing is ever visible behind or below it.
- Content approaching the message bar or the header fades out, the way the system does at a scroll edge, so no bright text or cyan smears show through the glass and nothing sits half hidden against the switch. The first item in a list starts below the header.
- At the largest text sizes no label wraps mid word. Button pairs such as Approve and Skip stack vertically when they no longer fit side by side. The switch keeps clear padding around both labels and caps its own text size if needed.
- Icons are light outline glyphs: SF Symbols, or drawn from the mockup SVG where no symbol matches (calendar, menu), as in the mockups: an outline calendar for Today and a staggered three line menu glyph, never filled glyphs.
- Content stays matte as specified: background, cards, bubbles, list rows. The light bar stays a solid glowing shape and never gets glass.
- Content scrolls underneath the glass header and input bar so the glass has something to refract. No opaque header background.
- Real system material only, never a hand made blur or gradient imitation. With Reduce Transparency on, glass falls back to the matte surface color.

## The light bar

One object that persists across the app. It is the same bar as the desk enclosure.

- Unlock (Unlock2): enclosure shape centered, bar dim (#1F6E7C). On Face ID success the bar lights (600 ms), then the enclosure fades and scales to 1.25 (900 to 1200 ms, 500 ms delay) while the bar stays put; header and greeting fade in after about 1300 ms.
- Talk states (Flow2), bar 230 x 10:
  - Ready: slow breath, 4 s, scaleX 0.90 to 0.96, opacity 0.55 to 0.8, faint glow.
  - Listening: scaleX between 0.82 and 1.08 on a 0.9 s loop in the mockup; in the app drive it from live mic level. Bright glow, reflection bars visible, transcript appears in muted color as words arrive.
  - Thinking: a highlight sweeps along a dim bar, 1.1 s linear loop.
  - Speaking: pulses in width and height, 1.3 s loop in the mockup; in the app drive it from output audio level. Strongest glow.
- Talk to Chat: the bar shrinks to an 18 x 4 marker and travels to sit beside Nova's newest message (650 ms, cubic-bezier .3 .8 .3 1); Talk content fades out, chat fades in after 350 ms; the switch pill slides. Chat to Talk is the exact reverse.
- In Chat, every Nova message is plain text with the small glowing marker; user messages are raised bubbles on the right.
- Respect Reduce Motion: no looping animation, crossfades only.

## Screens

- Chat (Chat2): timestamp, bubbles, inline "Needs your tap" card, pill input with a round send button.
- Approvals (Approvals2): waiting cards on top, then Earlier with a status line per item (for example "Sent from your Mac, yesterday 7:02 PM"). This status line replaces the old "Your Mac will send shortly" banner. Session follow up card: Completed, Canceled, Skip for now. Canceled opens an in card confirm: "Are you sure? This marks the session Canceled in Evallo, and Evallo emails the family." with "Yes, cancel it" and "Go back".
- Reminder review (Batch2): one screen per night, each draft editable with its chat name and Skip, one "Send all" button, "Sends from your Mac. Expires in 2 hours."
- Memory (Memory2): search, "Nova noticed, keep it?" with Keep and Discard, topic filter chips, then known memories.
- Nightly review (Night2): progress bar computed live from task rows, conversation, "Tomorrow's must dos" card with Confirm plan, Close button in the header.

## Icon

Icon2 shows three options; Lethanial picks one. Build it layered in Icon Composer so iOS supplies the glass, dark and tinted variants.

## Mockup corrections (Nov 29)

Where a mockup conflicts with this spec, the plan or these notes, the mockup is wrong.

- Flow2: literal `{{small}}` text and any moment where the bar or its glow sits behind a chat message are prototype glitches. During Talk to Chat and back, the bar is always in front and never overlaps readable text.
- Approvals2: the "Are you sure?" confirm replaces the Completed, Canceled and Skip for now row inside the card. They are never visible together. Go back restores the row.
- Unlock2: the greeting and status line appear only after the enclosure has faded. Nothing overlaps the enclosure. "Replay the unlock" and "Tap to preview the unlock" are prototype controls and do not exist in the app.
- Already decided: reminder drafts are read only (no "Edit any of them"); other calendars are muted grey; Today's bottom button reads "Add a task"; the name is Lethanial everywhere, Settings included; the Ready line is "Tap anywhere to talk".

## Known gaps to flag, not invent

- The Chats list needs multiple chat threads on the backend, which do not exist yet. Until then show the existing History there.
- Memory topic chips need a category on each memory; hide the chips if the API has none.
- Today's schedule blocks need a calendar read for the selected day.
