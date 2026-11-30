# Nova

**Native SwiftUI companion app for [M.I.L.E.S.](https://github.com/Lethanial-Leveille/miles), a voice AI assistant running on a Raspberry Pi 5.**

Nova is the remote interface for M.I.L.E.S. (Modular Intelligent Learning and Execution System). The Pi handles voice, wake word detection, speaker verification, and TTS in my room. Nova lets me talk to it from anywhere in the world, by typing or out loud.

Built from scratch in Swift with zero third party dependencies.

---

## Demo

Watch the full demo on LinkedIn: [linkedin.com/in/lethanial-lee-leveille](https://www.linkedin.com/in/lethanial-lee-leveille)

---

## Features

- **Talk Mode**: a full screen spoken conversation. Nova listens, answers in the same ElevenLabs voice she uses in my room, then waits for a tap before listening again. A six bar waveform follows my voice while she listens and hers while she speaks. Tap to talk, to send early, or to cut her off and answer.
- **Streaming chat** over Server Sent Events. Replies appear as they are written, and while a tool runs the indicator says what she is doing ("Checking your calendar"). Return sends; tap the conversation, swipe down on it, or use the keyboard button in the composer to put the keyboard away.
- **Markdown replies** rendered by a parser written for this app: headings, nested lists, quotes, code blocks and tables.
- **One conversation across devices**: chat opens on the last 20 messages, including what was said out loud in the room, marked with a speaker icon.
- **Face ID login that survives token expiry**, with 60 minute JWTs renewed quietly in the background.
- **On device speech input** via SFSpeechRecognizer with auto stop after 2 seconds of silence.
- **Memory Bank**: review memories Nova inferred on her own (approve or reject), add new ones, and edit them with the full wording history kept. Memories that read alike are offered as possible duplicates to merge, keep both, or keep one, and a pending memory close to a stored one shows it alongside.
- **Your week**: seven days of Google Calendar, with events on Nova's own calendar editable in place.
- **Reminders and timers** with live countdowns and swipe to cancel.
- **Lists**: every list Nova keeps from "add eggs to my grocery list". Tap an item to check it off and tap it again under BOUGHT to put it back. Adding stays voice only.
- **Navigation**: no tab bar. The home screen has a glass header with a Today button, a Talk and Chat switch, and a Menu button. Talk and Chat stay mounted and crossfade, so Chat keeps its place and your draft. Menu holds the conversation log by day, Approvals, Memory, Lists, Reminders, Sessions and Settings. Every pushed screen has a round back button, and the edge swipe back still follows your finger.
- **Today**: a week strip (today and the next six days), the schedule for the chosen day (cyan stripe for MILES events you can edit, grey for other calendars), its tasks (one tap finishes or reopens, swipe a task to move it to the backlog), and the backlog, which folds behind one row when it is long. The day starts at 4am, and just after midnight the screen says it is still yesterday.
- **Home or away**: a geofence around home (Core Location's CLMonitor) tells the Pi when I leave and come back, so Nova can tell an empty apartment from a quiet one. Only "home" or "away" leaves the phone, never coordinates. It runs on a long lived device token that can only report this and Health data, since a login lasts an hour and the phone is in my pocket when it matters.
- **Push notifications**: a reminder or timer that comes due reaches the phone through Apple's push service, not only the speaker in my room. Settings has a button that sends a test, so the whole chain can be checked in seconds.
- **Apple Health sync**: when the app opens it reads the last two weeks of steps, active calories, body weight and workouts from Health and sends a copy to the Pi, so I can ask Nova in my room how far I ran or what I weigh. Read only; the app never writes to Health.
- **Diagnostics** for the Pi: uptime, core temperature, response latency, and whether each backend service is running.
- **Conversation history** grouped by day, with search and pull to refresh.
- **Dynamic Type** throughout, and a custom design system in electric cyan, off white, and black.

---

## Tech Stack

| Layer | Technology |
|-------|-----------|
| UI Framework | SwiftUI (iOS 26+) |
| Concurrency | Swift async/await, MainActor by default |
| Networking | URLSession, with `bytes(for:)` for Server Sent Events |
| Auth | JWT (HS256, 60 minute tokens renewed through `/auth/refresh`), iOS Keychain Services |
| Biometrics | LocalAuthentication, plus a Keychain item gated by `.biometryCurrentSet` |
| Speech Recognition | SFSpeechRecognizer (on device) with AVAudioEngine |
| Voice Playback | AVAudioPlayer, mp3 synthesized on the Pi |
| State Management | ObservableObject + @StateObject + @EnvironmentObject |
| Theme System | Custom Theme.swift design tokens, forced dark mode |
| Dependencies | None |

---

## Architecture

### Auth Flow

```
LoginView
   └─> AuthManager (ObservableObject)
          └─> AuthService (login, renewal, Keychain)
          └─> APIService (auth header injection)
                 └─> 401 callback → AuthManager.handleUnauthorized()
                        └─> isAuthenticated = false
                               └─> SwiftUI auto routes back to LoginView
```

`AuthManager` owns `@Published var isAuthenticated`. Any 401 from the Pi triggers `handleUnauthorized()`, which clears the token and flips the bool, and SwiftUI returns to the login screen through the environment object.

The backend has no refresh token, only access tokens that last an hour. So the app renews a token during its last 10 minutes, and a password login also stores the password in a Keychain item that only Face ID can unlock. When the hour does run out, Face ID reads it and logs in fresh, and the user never types the password again.

### Talk Mode

```
TalkSession loop
   ├─ listen   SpeechService.listen()  →  one utterance, ended by 1.2s of silence or a tap
   ├─ send     ChatService.send(channel: .voice)  →  POST /chat/stream
   ├─ speak    POST /speak with the finished reply  →  mp3 stream  →  VoicePlayer
   ├─ wait     for a tap, so a quiet room is never taken as the next turn
   └─ repeat until closed
```

The `voice` channel asks Nova to write for the ear: no markdown, symbols spelled out. Every turn goes through the same `ChatService` as typing, so a spoken conversation is in the chat afterwards.

VoicePlayer starts on the first chunk of the mp3 instead of waiting for the whole file: AudioFileStream finds the frames, AVAudioConverter decodes them, and an AVAudioPlayerNode plays each piece as it arrives. The recognizer is given the family's names, so it stops hearing them as other words. Each turn logs one `[Nova] Talk turn` line to the console with the time spent at every step, from the last words heard to her voice.

### App Structure

```
NovaApp
   └─> AuthManager (@StateObject, injected as environmentObject)
          ├─ LoginView (when !isAuthenticated)
          └─ HomeShell (when isAuthenticated). No tabs.
                 ├─ header: Today button, Talk and Chat switch, Menu button
                 ├─ Talk and Chat, both always mounted, crossfading
                 │      ├─ TalkHome (light bar, greeting; a tap opens TalkView)
                 │      └─ ChatView (streamed chat, speech input)
                 └─ one NavigationStack for everything pushed
                        ├─ TodayView (week strip, schedule, tasks) → CalendarView (whole week)
                        └─ MenuView
                               ├─ Chats: one row per day → DayLogView, HistoryView (search)
                               ├─ ApprovalsView, MemoriesView → MemoryDetailView
                               ├─ ListsView → ListDetailView, RemindersView
                               ├─ SessionsListView → SessionView
                               └─ SettingsView
                                      ├─ SystemView (diagnostics)
                                      └─ Notifications, Home, Apple Health, Voice, About, Logout
```

### Backend Communication

Nova talks to the Pi at `https://miles.lethanial.com` over HTTPS through a Cloudflare Tunnel.

| Endpoint | Method | Purpose |
|----------|--------|---------|
| `/auth/login`, `/auth/refresh` | POST | Issue and renew the JWT |
| `/chat/stream` | POST | A chat turn as Server Sent Events |
| `/chat` | POST | The same turn in one response, the fallback |
| `/speak` | POST | A finished reply as mp3 in Nova's voice |
| `/history` | GET | Paginated conversation log |
| `/memories`, `/memories/pending` | GET | Active memories and ones awaiting approval |
| `/memories`, `/memories/{id}` | POST, PATCH, DELETE | Add, edit, remove |
| `/memories/{id}/approve`, `/memories/{id}/history` | POST, GET | Approve, and wording history |
| `/memories/similar`, `/memories/similar/dismiss` | GET, POST | Possible duplicates, and keeping both |
| `/memories/merge/draft`, `/memories/merge` | POST | Draft a combined wording, and merge two into one |
| `/calendar/events`, `/calendar/events/{id}` | GET, PATCH, DELETE | The week, and edits to Nova's events |
| `/reminders`, `/reminders/{id}` | GET, DELETE | Open reminders and timers |
| `/lists`, `/lists/{id}/items` | GET | Lists, and one list's items with its purchase history |
| `/lists/items/{id}/check`, `/lists/items/{id}/uncheck` | POST | Check an item off or put it back, both safe to repeat |
| `/tasks/overview`, `/tasks` | GET, POST | Today, the next days and the backlog, and adding a task |
| `/tasks/{id}`, `/tasks/{id}/complete`, `/tasks/{id}/reopen`, `/tasks/{id}/backlog` | PATCH, DELETE, POST | Rename, change the days, delete, finish, reopen, backlog; each write carries an Idempotency-Key |
| `/tasks/changes/{id}/undo` | POST | Undo the newest change, within 30 minutes |
| `/auth/device` | POST | A long lived token that can only make the phone's background writes |
| `/presence/phone` | POST | Home or away, when the geofence is crossed |
| `/push/register`, `/push/unregister`, `/push/test` | POST | Tell the Pi this phone's push token, forget it at logout, and send a test |
| `/health/sync` | POST | The last two weeks of Health data, replacing the Pi's copy of each day |
| `/status`, `/status/details` | GET | Connection check and diagnostics |

---

## Design System

Nova is moving to design direction D (`docs/design/NOVA_DESIGN_SPEC.md`). Every colour, size, radius and timing lives in `Theme.swift`, and views never write their own.

- **One cyan.** Accent `#5EE6FF` on graphite `#0A0C0E`, with surfaces `#15181B` and `#1B2024`. Done is cyan too. A failure is said in words beside a warning triangle in primary text, never in red or green.
- **Type.** Space Grotesk Medium for the wordmark, the Talk line and screen titles; Inter for everything else. Both are bundled under `Nova/Fonts` with their OFL licences, and both scale with Dynamic Type.
- **The light bar.** One lit line is Nova: it breathes when ready, follows his voice while listening, carries a travelling light while she thinks, and pulses with her voice while she speaks. It sleeps before Face ID and becomes a small marker beside her messages in Chat.
- **Glass on floating controls only.** The Today and Menu buttons, the Talk and Chat switch, the message bar and round back buttons use the system iOS 26 glass, and nothing else does. The switch's selected segment is neutral (#22272C, primary text), never cyan; cyan fill is only for primary actions such as Approve and Send. The pinned "Needs your tap" card is the solid approval card, never glass, and the scroll area ends above it. Content stays matte, scrolls under the glass header and message bar (system `safeAreaBar` with the soft scroll edge effect) and fades out as it nears either one (`novaScrollEdgeFade`), so no bright text or cyan shows through. Round buttons use light outline glyphs. Reduce Transparency gives the matte surface instead.
- **Motion.** Springs and named timings from `Theme.Motion`. With Reduce Motion on, nothing loops and every change is a crossfade.

Shared pieces live in `Nova/Components`: `PillButton`, `PillButtonPair`, `Card`, `ApprovalCard`, `RoundIconButton`, `SectionLabel`, `LightBar`, and the glass controls in `Glass.swift`. A debug build launched with `-novaGallery` shows all of them with made up text and no network. Further debug arguments open a section (`-novaGallerySection type`, `buttons`, `icons`, `cards`, `bars` or `glass`), show one bar state alone (`-novaGalleryBar listening`), hold the fake level still (`-novaGalleryLevel 0.7`), open the glass layout scrolled (`-novaGalleryScroll 300`) or without its pinned card (`-novaGalleryPinned NO`), and draw glass as its Reduce Transparency fallback (`-novaMatteGlass`). The header of `Nova/Debug/ComponentGallery.swift` lists them too. Screens not yet restyled use the old names in `Theme.swift`, which now point into this palette.

A service that is down is still shown by shape rather than colour: a hollow dot and the word DOWN. Dark mode is forced via `.preferredColorScheme(.dark)`, intentionally.

The app icon is a custom voice waveform mark (six bars on pure black), and the same six bars animate on the login screen and in Talk Mode.

---

### Fixtures (debug builds only)

Launch a Debug build with `-novaFixtures` to run signed in with made up people, tasks, events, approvals and history, and no network: every request is answered by a `URLProtocol` on the shared session, and anything it has no answer for fails with a logged error. The Keychain is not touched, and push registration, Health sync and location are off. `-novaFixturesEmpty` empties every list and `-novaFixturesFail` fails every request, for the empty and failed states. Other arguments reach a screen without tapping: `-novaStartScreen talk|chat|menu|today|calendar|approvals|memory|lists|reminders|sessions|settings|history`, `-novaChatScrollTo 6`, `-novaStartDay 1`, `-novaScrollToEnd`, `-novaFixturesBacklog 7`, `-novaReportSwipe`. None of this code exists in a Release build.

## Project Structure

```
Nova/
├── NovaApp.swift              # App entry, auth state routing
Nova.entitlements              # Capabilities the app is signed with (push)
│
├── Views/
│   ├── LoginView.swift        # Animated waveform, Face ID, password
│   ├── HomeShell.swift        # The root: header, Talk and Chat, the one NavigationStack
│   ├── TalkHome.swift         # Talk side for now: bar, greeting, tap opens Talk Mode
│   ├── MenuView.swift         # Chats by day, then Approvals, Memory, Lists and the rest
│   ├── TodayView.swift        # Week strip, schedule, tasks, Add a task
│   ├── DayLogView.swift       # One day of the conversation log
│   ├── NewTaskSheet.swift     # Add a task
│   ├── ChatView.swift         # Streamed chat, composer, mic
│   ├── TalkView.swift         # Full screen Talk Mode
│   ├── HistoryView.swift      # Grouped by day, search
│   ├── SettingsView.swift     # Entry point for every screen below
│   ├── SystemView.swift       # Diagnostics
│   ├── MemoriesView.swift     # Memory Bank, approval queue, possible duplicates
│   ├── MemoryDetailView.swift # One memory and its wording history
│   ├── CalendarView.swift     # Your week, event editor
│   ├── RemindersView.swift    # Reminders and live timers
│   └── ListsView.swift        # Every list, and one list to check off
│
├── Components/
│   ├── ThreadMessage.swift    # One message on the conversation thread
│   ├── MarkdownText.swift     # Renders parsed markdown blocks
│   ├── NovaTypingIndicator.swift # Nova thinking: a purple ring on the thread
│   ├── TalkWaveform.swift     # The six bars, driven by audio level
│   ├── MemoryEditor.swift
│   ├── ScreenHeader.swift
│   ├── SectionLabel.swift     # The small uppercase label above a group
│   ├── PillButton.swift       # Primary, secondary and large pill buttons
│   ├── Card.swift             # Card and ApprovalCard
│   ├── RoundIconButton.swift  # The 44 point round header button
│   ├── Glass.swift            # Glass for floating controls, GlassSwitch, GlassInputBar
│   ├── FloatingChrome.swift   # Header and message bar layout, pinned card, scroll edge fades
│   ├── LightBar.swift         # The light bar in every state
│   └── LightBarState.swift    # Its states, and Talk's phase mapped onto them
│
├── Fonts/                     # Space Grotesk and Inter, with their OFL licences
├── Debug/
│   ├── ComponentGallery.swift # Debug builds only, behind -novaGallery
│   └── Fixtures.swift         # Debug builds only, behind -novaFixtures
│
├── Services/
│   ├── APIService.swift       # Every route, SSE parsing, 401 handling
│   ├── AuthManager.swift      # ObservableObject, owns isAuthenticated
│   ├── AuthService.swift      # Login, renewal, Face ID
│   ├── ChatService.swift      # A chat turn, streamed or blocking
│   ├── LocationService.swift  # The geofence around home, reported as home or away
│   ├── DeviceToken.swift      # The narrow long lived token for background writes
│   ├── PushService.swift      # Push permission and token, and the app delegate APNs needs
│   ├── HealthService.swift    # Reads HealthKit and sends a copy to the Pi
│   ├── SpeechService.swift    # SFSpeechRecognizer, on device only
│   ├── TalkSession.swift      # The Talk Mode loop
│   ├── TalkPhase.swift        # Where a Talk turn is
│   ├── TalkTiming.swift       # Per turn latency line for the console
│   └── VoicePlayer.swift      # Streams Nova's voice as it arrives, awaitable
│
├── Models/                    # Codable structs for API responses
│
└── Utilities/
    ├── Theme.swift            # Colour, type, spacing, radii and Motion tokens
    ├── ScaledFont.swift       # novaFont, novaText, novaDisplay, Dynamic Type
    ├── MarkdownParser.swift   # Markdown to blocks, Foundation only
    ├── KeychainHelper.swift   # Keychain wrapper, biometry gated items
    ├── ServerDate.swift       # The backend's timestamps
    └── Constants.swift        # API base URL, Keychain keys
```

---

## Notable Engineering Decisions

**No third party dependencies.** Every line in this app is either Swift standard library or Apple framework, including the markdown parser. This was a deliberate constraint to deepen Swift fluency and avoid SPM/CocoaPods overhead for a single developer project.

**One voice, synthesized once.** Nova's voice runs on ElevenLabs `eleven_v3`, which voices every request on its own. Sending a reply one sentence at a time would start audio sooner, but she comes back sounding like a different speaker partway through. So Talk Mode waits for the finished reply and asks for it whole. It costs about a second before she starts, and she sounds like herself.

**A turn that started is never retried.** A chat turn can create calendar events or set timers, and the Pi finishes it even if the phone loses the connection. Sending it again would run those tools twice. So only a stream that never opened falls back to the blocking route, and closing Talk Mode mid turn still lets the reply land in the chat.

**Streaming with a reset.** When Nova calls a tool, the sentence she wrote beforehand is not part of the answer. The stream sends a `reset` event, and the app drops that bubble and starts the reply over rather than showing text that never makes it into history.

**On device speech recognition only.** `SFSpeechRecognizer` is configured with `requiresOnDeviceRecognition = true`, so transcription happens locally without sending audio to Apple's servers.

**Secrets in the Keychain, not UserDefaults.** The token lives in the Keychain, and the stored password sits behind `.biometryCurrentSet`, so enrolling a new face or fingerprint invalidates it.

**The backend's clock, read as it is.** The Pi stores timestamps in local time with no offset. They are kept as strings and parsed as local time in one place, `ServerDate`, instead of pretending they are UTC.

---

## Running Locally

This app requires the M.I.L.E.S. Pi backend running and reachable.

1. Clone the repo: `git clone https://github.com/Lethanial-Leveille/miles-app.git`
2. Open `Nova.xcodeproj` in Xcode 16 or later
3. Under Signing & Capabilities, pick your own team and change the bundle identifier
4. Update `Nova/Utilities/Constants.swift` to point to your own backend URL
5. Build and run on a physical iPhone (Face ID and on device speech need real hardware)

The Pi backend code lives at [github.com/Lethanial-Leveille/miles](https://github.com/Lethanial-Leveille/miles).

---

## Roadmap

- [x] Speech output: full voice conversations through the app (Talk Mode)
- [ ] Voice barge in: interrupt Nova by speaking over her, not just by tapping
- [ ] Tiered voice security: multi user permission system using voice embeddings
- [ ] iPad layout polish via NavigationSplitView
- [ ] Mac Catalyst support
- [ ] Apple Watch companion target
- [ ] Apple Health integration for morning briefing context

---

## About

Built by Lethanial Leveille, Computer Engineering student at the University of Florida, Class of 2029. Targeting embedded and firmware engineering.

- Portfolio: [lethanial.com](https://lethanial.com) (under construction)
- LinkedIn: [linkedin.com/in/lethanial-lee-leveille](https://www.linkedin.com/in/lethanial-lee-leveille)
- Email: leveillelethanial@gmail.com

---

## License

Personal project. Code is provided as is for portfolio review purposes.
