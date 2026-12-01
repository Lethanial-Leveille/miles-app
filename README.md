# Nova

**Native SwiftUI companion app for [M.I.L.E.S.](https://github.com/Lethanial-Leveille/miles), a voice AI assistant running on a Raspberry Pi 5.**

Nova is the remote interface for M.I.L.E.S. (Modular Intelligent Learning and Execution System). The Pi handles voice, wake word detection, speaker verification, and TTS in my room. Nova lets me talk to it from anywhere in the world, by typing or out loud.

Built from scratch in Swift with zero third party dependencies.

---

## Demo

Watch the full demo on LinkedIn: [linkedin.com/in/lethanial-lee-leveille](https://www.linkedin.com/in/lethanial-lee-leveille)

---

## Features

- **Talk**: a spoken conversation on the home screen, under one lit bar that breathes when ready, follows my voice while listening, carries a travelling light while she thinks and pulses with her voice while she speaks. Nova answers in the same ElevenLabs voice she uses in my room. It only starts listening on a tap; a tap sends what I said at once, listens again while she thinks (her earlier answer still lands in Chat, with a note when it does), or cuts her off; a long press stops everything. After she answers it listens again by itself, and rests after 8 seconds of quiet. Leaving Talk, or the app, always puts the mic away.
- **Streaming chat** over Server Sent Events. Replies appear as they are written, and while a tool runs the line where her answer will arrive says what she is doing ("Checking your calendar"). My messages are raised bubbles on the right; hers are plain text with a small lit mark, and the mark beside her newest one is Talk's bar itself, which travels there when I switch. Return sends; tap the conversation, swipe down on it, or use the keyboard button in the message bar to put the keyboard away.
- **Markdown replies** rendered by a parser written for this app: headings, nested lists, quotes, code blocks and tables.
- **One conversation across devices**: chat opens on the last 20 messages, including what was said out loud in the room, marked with a speaker icon.
- **Face ID login that survives token expiry**, with 60 minute JWTs renewed quietly in the background. The lock screen is the desk enclosure with the light bar asleep in it; Face ID is asked for at once, with the password behind "Use password" and any failure said in words. On success the bar lights where it sleeps, the enclosure fades and grows away around it, and only then do the header and the greeting arrive, with "Connected to your Pi" under it once the Pi has answered. The mic never opens on unlock, and a tapped notification waits until the unlock has finished before its screen opens.
- **On device speech input** via SFSpeechRecognizer with auto stop after 2 seconds of silence.
- **Memory Bank**: search, then "Nova noticed, keep it?" with Keep and Discard (and a way to change the wording first), topic chips built from the categories that exist (hidden when fewer than two), then the known memories with their category as the caption. Add new ones, and edit them with the full wording history kept. Memories that read alike are offered as possible duplicates to merge, keep both, or keep one, and a pending memory close to a stored one shows it alongside.
- **Nightly review**: the conversation with Nova under a glass header with Close, and a live progress bar: done over all of today's task rows, the same ones Today shows. It follows a task ticked or unticked anywhere in the app at once, reloads when the app comes back, after each reply and when the Pi's day turns over at 4am, and says "No tasks today" or "Could not load today's tasks" instead of a bar when it has nothing to count.
- **Settings** in four groups (You, Nova, Connections, System), every setting kept, including Talk opens first, Talk captions and Auto-send. Rows with nothing behind them are not drawn.
- **Every list screen has four states**: a shaped placeholder on the first load, the data, its own words when empty, and a reason with Try again when it failed. A failed refresh keeps the data and adds a small "Could not refresh" line. The last result of each screen is held in memory only.
- **Your week**: seven days of Google Calendar, with events on Nova's own calendar editable in place.
- **Reminders and timers** with live countdowns and swipe to cancel.
- **Lists**: every list Nova keeps from "add eggs to my grocery list". Tap an item to check it off and tap it again under BOUGHT to put it back. Adding stays voice only.
- **Navigation**: no tab bar. The home screen has a glass header with a Today button, a Talk and Chat switch, and a Menu button. Talk and Chat stay mounted and crossfade, so Chat keeps its place and your draft. Menu holds the conversation log by day, Approvals, Memory, Lists, Reminders, Sessions and Settings. Every pushed screen has a round back button, and the edge swipe back still follows your finger.
- **Approvals**: everything Nova's Mac is waiting on, with the exact words and the chat they go to. The newest waiting request is also pinned as a "Needs your tap" card above the hint in Talk and above the message bar in Chat. Approve shows "Sending" at once and settles to what the Pi says; if the Pi refuses, the card rolls back with its words; if the answer is lost, the card says "Checking", reads the request back and settles to what the Pi has, and if that fails too it says it is not sure and offers no resend. A request that is not settled is locked on every screen, so it can never go out twice. Several waiting reminder texts become one "Review drafts" screen: read only, Skip on each, one "Send all N" that sends only the drafts shown and not skipped, one at a time, with each draft's result and a summary like "2 sent, 1 expired". Session follow ups ask "Are you sure?" in the card before Canceled, which emails the family. Earlier lists what was decided in this launch, with the Mac's own result line.
- **Today**: a week strip (today and the next six days), the schedule for the chosen day (cyan stripe for MILES events you can edit, grey for other calendars), its tasks, and the backlog, which folds behind one row when it is long. Tasks do everything the old Tasks tab did: the circle finishes or reopens (the row says Sending until the Pi answers), a tap on the title edits it in place (a track's title says why it cannot), the repeat badge opens a sheet to change the days or stop the repeat, links open in their app, swipe right finishes or reopens, swipe left deletes or moves to the backlog, and a delete, finish or repeat change offers Undo for five seconds above Add a task. Add a task can make a task repeat daily or on chosen days. A refused tap after the Pi's day has turned over, or on a track that has moved on, says so and reloads without trying again. What a task action says is pinned above Add a task, so it is on screen however far down the row was, and VoiceOver announces it and the undo toast. The day starts at 4am, and just after midnight the screen says it is still yesterday. A per week item says "1 of 3 this week", a weekly item kept after its missed day says "From Sunday", and a placed item with no free slot says "Couldn't find a time today." under its title, plainly, since it is not a failure. The daily steps row has no circle: it checks itself from the Oura ring, and a tap where the circle would be says so. Bible chapters open in YouVersion (Safari when the app is not there). Paused items are listed at the end with the day each comes back and a Resume button, one row per pause: a paused group ("Workouts") or track shows once, with its items named under it and one Resume for them all. Resume ends the pause and offers Undo, naming what resumed, or, for an item that comes back through a Hevy card, opens that card in Approvals.
- **Hevy and coach cards** in Approvals: the summary, the coach's "Why", then each routine's whole before and after, scrollable and monospaced, with removed and added lines marked by a symbol and weight, never by color. Approve and Skip (or the variation to swap in) go through the same approval engine and settle to the Pi's own sentence ("Updated Lift L1. Refresh routines in the Hevy app."); a coach note has OK only. Pinned in Talk or Chat, a routine change offers Approvals, so it is never approved without its whole change on screen.
- **Home or away**: a geofence around home (Core Location's CLMonitor) tells the Pi when I leave and come back, so Nova can tell an empty apartment from a quiet one. Only "home" or "away" leaves the phone, never coordinates. It runs on a long lived device token that can only report this and Health data, since a login lasts an hour and the phone is in my pocket when it matters.
- **Push notifications**: a reminder or timer that comes due reaches the phone through Apple's push service, not only the speaker in my room. Settings has a button that sends a test, so the whole chain can be checked in seconds. A Hevy or coach card comes with no lock screen buttons (`MILES_REVIEW`): a tap opens it in Approvals, so a routine change is never approved without its before and after on screen. An Approve on an older push reads the request first and opens a card, or anything it cannot read, instead of approving it.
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
UnlockGate (lock screen: UnlockStage + UnlockControls)
   └─> AuthManager (ObservableObject)
          └─> AuthService (login, renewal, Keychain)
          └─> APIService (auth header injection)
                 └─> 401 callback → AuthManager.handleUnauthorized()
                        └─> isAuthenticated = false
                               └─> SwiftUI auto routes back to the lock screen
```

`AuthManager` owns `@Published var isAuthenticated`. Any 401 from the Pi triggers `handleUnauthorized()`, which clears the token and flips the bool, and SwiftUI returns to the lock screen through the environment object. A login from the lock screen also sets `unlocked`, so Home plays the unlock; a launch that is already signed in shows Home at once.

### Unlock

The lock screen lays out an invisible copy of Home's header and places the sleeping bar with Talk's own rule, so the bar sleeps exactly where Talk's bar lives. On success the lock screen gives way to Home in the same frame, and Home draws the same enclosure and bar there and runs the unlock on one clock (`UnlockTimeline`, a pure type checked by `Tests/UnlockTimelineChecks.swift`, with its numbers in `Theme.Motion`): the bar lights over 600 ms, the enclosure fades over 900 ms and grows to 1.25 over 1200 ms after 500 ms while the bar stays put, then the header, the greeting and the status line fade in from 1400 ms, the moment the enclosure has gone, while the bar settles into Ready. Only the lock screen's own controls fade out by themselves. With Reduce Motion the same steps are 300 ms crossfades and nothing grows. `PushRouter` holds a tapped notification until the last fade has finished.

The backend has no refresh token, only access tokens that last an hour. So the app renews a token during its last 10 minutes, and a password login also stores the password in a Keychain item that only Face ID can unlock. When the hour does run out, Face ID reads it and logs in fresh, and the user never types the password again.

### Talk

```
Ready ──tap──> Listening ──tap, or 1.2 s after the last words──> Thinking ──reply──> Speaking
  ^               │ nothing heard and a tap, or 8 s of quiet          │ tap: listen again   │ tap: cut off, listen
  │               v                                                    v                     │ she finishes: listen
  └──────────── Ready <──── long press from anywhere, or leaving Talk or the app ────────────┘
```

The rules (T1 to T9 in `docs/work/nova-redesign-plan.md`) are one pure function, `TalkRules`, checked by `Tests/TalkRulesChecks.swift`. `TalkSession` only carries out what it returns, through a `TalkMic` (the on device recognizer) and a `TalkVoice` (`POST /speak`, streamed into VoicePlayer). Every turn goes through the same `ChatService` as typing, on the `voice` channel, which asks Nova to write for the ear. A turn that reached the Pi always finishes there and lands in Chat, even when Talk stopped waiting for it; words said meanwhile are held and sent the moment it finishes, since the Pi takes one turn at a time. The timings live in `Theme.Talk`.

VoicePlayer starts on the first chunk of the mp3 instead of waiting for the whole file: AudioFileStream finds the frames, AVAudioConverter decodes them, and an AVAudioPlayerNode plays each piece as it arrives. The recognizer is given the family's names, so it stops hearing them as other words. Each turn logs one `[Nova] Talk turn` line to the console with the time spent at every step, from the last words heard to her voice.

### App Structure

```
NovaApp
   └─> AuthManager (@StateObject, injected as environmentObject)
          └─ UnlockGate
                 ├─ UnlockStage and UnlockControls (when !isAuthenticated)
                 └─ HomeShell (when isAuthenticated), which plays the unlock after a login. No tabs.
                 ├─ header: Today button, Talk and Chat switch, Menu button
                 ├─ Talk and Chat, both always mounted, crossfading
                 │      ├─ TalkHome (TalkSession: the whole area is the tap target)
                 │      └─ ChatView (streamed chat, dictation)
                 ├─ BarLayer: the one light bar, over both, moved between their slots
                 └─ one NavigationStack for everything pushed
                        ├─ TodayView (week strip, schedule, tasks) → CalendarView (whole week)
                        └─ MenuView
                               ├─ Chats: one row per day → DayLogView, HistoryView (search)
                               ├─ ApprovalsView → ReminderReviewView, MemoriesView → MemoryDetailView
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

The app icon is a custom voice waveform mark (six bars on pure black). The lock screen shows the light bar asleep in its desk enclosure.

---

### Fixtures (debug builds only)

Launch a Debug build with `-novaFixtures` to run signed in with made up people, tasks, events, approvals and history, and no network: every request is answered by a `URLProtocol` on the shared session, and anything it has no answer for fails with a logged error. The Keychain is not touched, and push registration, Health sync and location are off. The fixtures hold five waiting requests (an Evallo change, a session follow up, and reminder drafts for Alex, Jordan and Sam); `-novaFixturesNoApprovals` leaves none, `-novaApprovalOutcome reject|timeout|timeoutLost` decides how the next approve ends (a 4xx, a timeout the Pi did receive, a timeout whose read back fails too), `-novaApprovalExpired 12` makes that id answer expired, `-novaApprovalDelay 1.5` makes an approve answer that late, and `-novaDecide "14:approve,13:skip,11:Completed"` decides those at launch for screenshots. `-novaTasksDone "1,2,4"` starts those fixture tasks finished (for the nightly bar). Today's fixture tasks include a track row (Reading) and a task that repeats on chosen days with a link (Stretching), and rename, delete, changing the days, stopping a repeat, finishing and undo all answer, changing only the fixture's own state. `-novaFixturesBackend` adds the pause, schedules and coach backend's rows to Today (a per week workout at "1 of 3 this week", a weekly walk "From Sunday", a placed task with "Couldn't find a time today.", the daily steps row, a Proverbs chapter with its YouVersion link and the BibleProject overview's YouTube search) and a Paused section whose three Resumes answer three ways (through Skill A's Hevy card, ended with Undo, and 409 not paused; `-novaResumeGone` makes them 404; `-novaFixturesGroupPause` pauses the workouts group too, with Run B under two pauses); `-novaFixturesHevy "15,16,17,18"` puts the Pi's Hevy cards in Approvals instead of the Mac's requests (an edit, a coach raise with its why, a coach note with OK only, a variation swap; 21 is a short note with nothing but its summary), and `-novaHevyOutcome changed` makes an approve answer "Your routine changed in Hevy since this was proposed" (`replaced`: card 15's approve, or card 18's choice, answers 410 because a newer card 20 replaced it) (all in `Nova/Debug/FixturesBackend.swift`, driven by `NovaUITests/BackendScreensUITests`). `-NovaUITestTasks` (on its own, no `-novaFixtures`) opens Today on a separate local fake with a one time task, seven track rows and a repeating task, and a small log of every write; `NovaUITests/TasksTapToEditUITests` and `TodayTasksUITests` drive it. More start screens reach the restyled ones (`night`, `system`, `day`, `memorydetail`, `listdetail`). `-novaFixturesEmpty` empties every list and `-novaFixturesFail` fails every request, for the empty and failed states. Other arguments reach a screen without tapping: `-novaStartScreen talk|chat|menu|today|calendar|approvals|review|memory|lists|reminders|sessions|settings|history`, `-novaChatScrollTo 6`, `-novaStartDay 1`, `-novaScrollToEnd`, `-novaFixturesBacklog 7`, `-novaReportSwipe`, and `-novaDriveSwitch` or `-novaDriveTalk` to switch sides or tap Talk through a turn on a timer, for repeatable recordings. `-novaFakeTalk` swaps in a fake mic and voice (`-novaFakeSpeech "Add milk"`, `-novaFakeVoiceSeconds 3`, `-novaTalkIdleTimeout 2`, `-novaFixturesTurnDelay 2`; the full list is in `Nova/Debug/FakeTalk.swift`), which is how `NovaUITests/TalkRulesUITests` checks every Talk rule with no microphone, speaker or server. `-novaUnlock` starts on the lock screen instead of signed in, with a fake Face ID (`-novaUnlockFaceID match|fail|real`, `-novaUnlockDelay 1`; `real` asks the simulator's own Face ID, matched with `xcrun simctl spawn <udid> notifyutil -p com.apple.BiometricKit_Sim.pearl.match`) and a made up password that opens only the fixtures, and `-novaUnlockStart password|typed|refused|failed` opens the lock screen on the password (typed: with the keyboard up), a refused password or a Face ID failure for screenshots, and `-novaUnlockLoseSession 0.2` loses the session that long after the first login, as a 401 mid unlock would; `-novaPushRoutes "approval:13@0,session:3@9"` delivers notification taps at those seconds after launch (`button:15:approve` is a lock screen Approve on an old category push and `tap:16:review` a tap on a `MILES_REVIEW` one, both run through `PushService.handle` as a real tap is), and `-novaReduceMotion` takes the unlock, the bar and the home shell down their Reduce Motion path without touching the simulator's settings. `NovaUITests/UnlockUITests` uses them. None of this code exists in a Release build.

## Project Structure

```
Nova/
├── NovaApp.swift              # App entry, auth state routing
Nova.entitlements              # Capabilities the app is signed with (push)
│
├── Views/
│   ├── UnlockView.swift       # The lock screen (enclosure, Face ID, password) and the hand over to Home
│   ├── HomeShell.swift        # The root: header, Talk and Chat, the one NavigationStack
│   ├── TalkHome.swift         # Talk: the bar's slot, what was said, notes, the whole area a target
│   ├── MenuView.swift         # Chats by day, then Approvals, Memory, Lists and the rest
│   ├── TodayView.swift        # Week strip, schedule, tasks (finish, rename, repeat, links, swipes, undo), Add a task
│   ├── TasksTabState.swift    # Today's tasks: overview, writes, the day guard, the undo toast's rules
│   ├── DayLogView.swift       # One day of the conversation log
│   ├── NewTaskSheet.swift     # Add a task, with a repeat
│   ├── RepeatSheet.swift      # A repeating task's days, or stop it
│   ├── UITestHarness.swift    # Debug builds only: Today on a local fake for NovaUITests (-NovaUITestTasks)
│   ├── ChatView.swift         # Streamed chat, composer, mic
│   ├── HistoryView.swift      # Grouped by day, search
│   ├── SessionView.swift      # Nightly review and other sessions, with the live progress bar
│   ├── SessionsListView.swift # Sessions by status, start tonight's review
│   ├── SettingsView.swift     # Four groups; entry point for every screen below
│   ├── SystemView.swift       # Diagnostics
│   ├── ApprovalsView.swift    # Waiting on you, then Earlier; the push router for a tapped request
│   ├── ReminderReviewView.swift # The reminder drafts, read only, Skip on each, Send all N
│   ├── MemoriesView.swift     # Memory Bank, approval queue, possible duplicates
│   ├── MemoryDetailView.swift # One memory and its wording history
│   ├── CalendarView.swift     # Your week, event editor
│   ├── RemindersView.swift    # Reminders and live timers
│   └── ListsView.swift        # Every list, and one list to check off
│
├── Components/
│   ├── ChatRows.swift         # Chat's bubbles, Nova's lines with their marks, timestamps
│   ├── ThreadMessage.swift    # One message on a session thread
│   ├── TaskLinkButton.swift   # A task's or a reply's link, a 44 point button
│   ├── MarkdownText.swift     # Renders parsed markdown blocks
│   ├── NovaTypingIndicator.swift # Nova thinking: a purple ring on the thread
│   ├── BarLayer.swift         # The one light bar, its slots, and the trip between them
│   ├── BarTravel.swift        # The trip's path, pure geometry
│   ├── MemoryEditor.swift
│   ├── ScreenHeader.swift
│   ├── SectionLabel.swift     # The small uppercase label above a group
│   ├── PillButton.swift       # Primary, secondary and large pill buttons
│   ├── Card.swift             # Card and ApprovalCard
│   ├── ApprovalCards.swift    # A request as a card (list or pinned), its status line, the pinned host
│   ├── HevyCardWords.swift    # A Hevy card's summary, why, notices and monospaced before and after
│   ├── RoundIconButton.swift  # The 44 point round header button
│   ├── Glass.swift            # Glass for floating controls, GlassSwitch, GlassInputBar
│   ├── FloatingChrome.swift   # Header and message bar layout, pinned card, scroll edge fades
│   ├── LightBar.swift         # The light bar in every state, and lighting up on unlock
│   ├── UnlockEnclosure.swift  # The desk enclosure the bar sleeps in, fading and growing away on unlock
│   ├── UnlockTimeline.swift   # The unlock's staging as values at a moment, pure
│   └── LightBarState.swift    # Its states, and Talk's phase mapped onto them
│
├── Fonts/                     # Space Grotesk and Inter, with their OFL licences
├── Debug/
│   ├── ComponentGallery.swift # Debug builds only, behind -novaGallery
│   ├── Fixtures.swift         # Debug builds only, behind -novaFixtures
│   ├── FixturesBackend.swift  # Debug builds only: pauses, the new Today rows and the Hevy cards
│   └── FakeTalk.swift         # Debug builds only: fake mic and voice, the probe the UI tests read
│
├── Services/
│   ├── Fetched.swift          # One read and its four states (first load, loaded, failed, refresh failed)
│   ├── ScreenCache.swift      # In memory last result of each screen, owned by the shell
│   ├── NightProgress.swift    # The nightly review's progress math, pure
│   ├── MemoryTopics.swift     # Memory's chips, filter, search and caption, pure
│   ├── APIService.swift       # Every route, SSE parsing, 401 handling
│   ├── AuthManager.swift      # ObservableObject, owns isAuthenticated
│   ├── AuthService.swift      # Login, renewal, Face ID
│   ├── ApprovalEngine.swift   # The one place that approves, skips or answers a request
│   ├── ApprovalLogic.swift    # Its decisions as pure functions (outcome to card state, locks, Send all)
│   ├── ChatService.swift      # A chat turn, streamed or blocking
│   ├── LocationService.swift  # The geofence around home, reported as home or away
│   ├── DeviceToken.swift      # The narrow long lived token for background writes
│   ├── PushService.swift      # Push permission and token, and the app delegate APNs needs
│   ├── HealthService.swift    # Reads HealthKit and sends a copy to the Pi
│   ├── SpeechService.swift    # SFSpeechRecognizer, on device only
│   ├── TalkSession.swift      # Carries out the Talk rules with the mic, voice and chat
│   ├── TalkRules.swift        # The Talk rules T1 to T9, a pure function
│   ├── TalkDevices.swift      # The mic and voice Talk uses, and their protocols
│   ├── TalkPhase.swift        # Ready, listening, thinking, speaking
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

**One voice, synthesized once.** Nova's voice runs on ElevenLabs `eleven_v3`, which voices every request on its own. Sending a reply one sentence at a time would start audio sooner, but she comes back sounding like a different speaker partway through. So Talk waits for the finished reply and asks for it whole. It costs about a second before she starts, and she sounds like herself.

**A turn that started is never retried.** A chat turn can create calendar events or set timers, and the Pi finishes it even if the phone loses the connection. Sending it again would run those tools twice. So only a stream that never opened falls back to the blocking route, and leaving Talk mid turn still lets the reply land in the chat.

**One engine decides every request, and a lost answer is not a failure.** Approvals, the reminder review, the pinned card in Talk and in Chat and the push sheet all call `ApprovalEngine`. Neither a refusal nor a silence is believed on its own: after any failed call (a 4xx, a 5xx, a timeout, a dropped connection) the card locks as "Checking", reads `GET /approvals/{id}` once and says what the Pi has. A request the Pi no longer has pending settles to its status; one it still has pending rolls back with the Pi's words; if the read fails too the card says it is not sure and there is no resend button. The ids that are not settled sit in one set, so Talk, Chat, Approvals and the review can never send the same request twice. The rules are `ApprovalLogic`, a pure type checked by `Tests/ApprovalEngineChecks.swift`.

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
