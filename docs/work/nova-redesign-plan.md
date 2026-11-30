# Nova redesign (direction D): plan and contract

Branch `design/nova-d` from `feature/tutoring-phase4` at f02b766, in its own worktree
(`~/PersonalProjects/MILES-dev/worktrees/nova-design-d`). Visual and navigation only. No backend
change, no merge, no push. Source of truth: `docs/design/NOVA_DESIGN_SPEC.md` and
`docs/design/mockups/*.dc.html`.

## 1. How it gets built

- One piece at a time. Each piece is built by a Sonnet builder in its own worktree branched from
  the current tip of `design/nova-d`, then fast forwarded into `design/nova-d` after your review.
- After each piece: simulator build, the check executables in `Tests/` compiled and run, screenshots
  of every touched screen in `docs/design/progress/<piece>/`, then stop for your review.
- The repo has no XCTest, snapshot or UI test target; its pattern is standalone check executables
  built with `swiftc`. New pure logic (light bar state mapping, progress math, optimistic rollback,
  greeting by hour, memory filter) gets a check executable in that same pattern. The one exception
  is a new XCUITest target `NovaUITests`, added in piece 3 because he asked for a UI test on every
  Talk interaction rule. It runs against `-novaFixtures` with a fake mic and a fake voice, so it
  needs no microphone, no account and no server.
- Screenshots and videos need data without your account. A DEBUG only launch argument
  `-novaFixtures` swaps the network for a `URLProtocol` fixture (the same trick the checks use) with
  fake people (Alex, Jordan, Sam) and fake memories. It compiles out of Release. Face ID in the
  simulator is matched with the simulator's own match notification. Nothing touches the Pi.

## 2. Screen map: existing view to mockup

| Mockup | Becomes | Built from |
| --- | --- | --- |
| Unlock2 | `UnlockView` (replaces the look of `LoginView`) | `LoginView`, `AuthManager.loginWithBiometrics`. Password fallback stays, behind "Use password". |
| Main2, Flow2 | `TalkScreen` inside the new `HomeShell` | `TalkView`, `TalkSession`, `TalkWaveform` (replaced by `LightBar`) |
| Chat2 | `ChatScreen` inside `HomeShell` | `ChatView`, `ChatService`, `ThreadMessage`, `MarkdownText`, `SpeechService` mic |
| Today2 | `TodayView` | `TasksTabView` + `TasksTabState` (tasks), `CalendarView` data (`GET /calendar/events`) |
| More2 | `MenuView` | rows that lived in the tab bar and in Settings |
| Approvals2 | `ApprovalsView` restyled | same routes: approve, skip, choose |
| Batch2 | `ReminderReviewView` (new screen, no new route) | pending `imessage` approvals |
| Memory2 | `MemoriesView` restyled | same routes; pending, duplicates, editor all kept |
| Night2 | `SessionView` restyled for `nightly_review` | `SessionService`, close and summarize |
| Settings2 | `SettingsView` regrouped | every existing row kept |
| (no mockup) | restyled with the same tokens and components | `HistoryView`, `ListsView`, `ListDetailView`, `RemindersView`, `CalendarView`, `SystemView`, `MemoryDetailView`, `MemoryEditor`, `ErrorDetailView`, `SessionsListView` |

Where everything that was a tab goes:
- Chat tab: the Chat side of the switch.
- Tasks tab: Today.
- Sessions tab: Menu, Sessions (the existing `SessionsListView`).
- History tab: Menu, Chats (see gaps).
- Settings tab: Menu, Settings.
- Calendar (YOUR WEEK): Today's week strip covers reading it; tapping an editable MILES block opens
  the existing `EventEditor` sheet. The full week list stays reachable from Today ("Whole week").
- Reminders and timers, and Diagnostics: Reminders gets a row in Menu under NOVA (the mockup has no
  home for it and it must stay reachable); Diagnostics is Settings, System, Pi status.
- Push routing (`PushRouter` sheet for approvals, error, session) and `nova://` links keep working,
  presented from `HomeShell` instead of the tab view. `nova://sessions` opens Menu, Sessions.

## 3. Pieces

1. **Foundation.** `Theme` rewritten with every token from the spec (colors, type, spacing, radii,
   animation values). Space Grotesk Medium and Inter (Regular, Medium, SemiBold) bundled as static
   TTFs with their OFL licence files, registered in Info.plist. `novaFont` keeps Dynamic Type through
   `Font.custom(_:size:relativeTo:)`. Components: `PillButton` (primary, secondary, large primary),
   `Card`, `ApprovalCard`, `RoundIconButton`, `SectionLabel` (new style), `LightBar` with ready,
   listening, thinking, speaking, plus the asleep and marker forms. A DEBUG gallery screen shows all
   of them for the screenshots.
   Glass control styles (spec, Liquid Glass section): `GlassRoundIconButton`, `GlassSwitch`
   (selected segment neutral, #22272C with primary text), glass pill for the message bar, all real `glassEffect` / `.glass` and `.glassProminent` button styles in a
   `GlassEffectContainer`, each falling back to the matte surface under Reduce Transparency.
2. **Shell.** `MainTabView` removed. `HomeShell` holds the header (Today, Talk and Chat switch,
   Menu), both screens mounted, and one `NavigationStack` for Menu, Today and sub screens. Opens on
   Talk (or Chat if "Talk opens first" is off). Menu and Today built.
3. **Talk and Chat**, including both transitions and the bar to marker travel.
4. **Approvals, reminder review, Memory, nightly review, Settings**, plus the restyle of the
   screens with no mockup.
5. **Unlock** with the enclosure transition; light bar on live mic and output level.
6. **Icon**, option 1 (the lit bar alone on graphite). Layers exported as separate files:
   `background` (graphite gradient), `glow` (the radial cyan glow), `bar` (the lit bar), each a
   1024 px PNG or SVG, plus exact Icon Composer steps.

Order (changed Nov 28): 1, then 6, then 2, 3, 4, 5. Piece 6 delivers the layer files and the Icon
Composer steps; he assembles the `.icon` file while piece 2 is built, and wiring his finished
`.icon` into the target happens as a short follow up once he hands it back.

## 4. Motion and feel (acceptance criteria for every piece)

Shared values live in `Theme.Motion` and nowhere else: `quick` (spring, response 0.25, damping 0.9),
`standard` (spring 0.4, 0.86), `slow` (spring 0.6, 0.9), `bar` (the travel: the spec's 650 ms timing curve .3 .8 .3 1, see 7.7), and the loop periods from the spec (ready 4 s, thinking 1.1 s). A grep check fails the piece if a
view file it adds or restyles contains a literal `duration:` or `.spring(` outside Theme. Old views
keep their literals until the piece that restyles them (Talk and Chat in 3, Login in 5, the rest in 4).

Continuity
- a. One light bar for the whole session: a single `LightBar` overlay owned by the root, positioned
  by anchor preferences the screens publish (unlock slot, Talk slot, newest Nova marker slot). It
  moves; it is never faded out and replaced. The per message markers in Chat are separate small
  static marks, except the newest, which is the real bar.
- b. Talk and Chat are both always mounted in a `ZStack` and crossfade. Chat scroll position and
  draft text survive any number of switches.
- c. Menu, Today and sub screens are `NavigationStack` pushes, so the back swipe follows the finger
  and can be abandoned mid swipe. The custom round back button hides the system bar, which by
  default kills the edge swipe; a small `UINavigationController` gesture delegate restores it. Each
  piece checks the edge swipe on every screen it touches.

Motion
- d. Springs for anything triggered; every animation is driven by state, so a second tap mid flight
  retargets from where it is. Nothing disables hit testing during an animation.
- e. As above, one set of values in Theme.
- f. Insertions and removals use transitions (cards, rows, approval states). Approve morphs into its
  status line in place; the Canceled confirm expands inside the card.

Responsiveness
- g. Every tap changes the screen in the same frame. For calls whose result the Pi decides
  (Approve, Completed, Canceled, task finish, memory keep), the card shows the chosen state at once
  as "Sending" and settles to the Pi's returned status; on failure it rolls back with the Pi's
  message in the card. It never claims done before the Pi says so, because a Yes can come back
  skipped and Canceled emails a family.
- h. No full screen spinners. Each screen keeps its last result in an in memory store (not on disk,
  so student names never land in a file) and shows it at once, refreshing quietly. Shaped
  placeholders only on the first load of a launch.
- i. Listening starts on tap with no wait: the audio session and recognizer are warmed while Talk
  is visible, and the bar reads the mic level every frame through a closure, as today.

Touch
- j. Haptics only: light tap on the switch, soft tick on listening start and stop, success on
  Approve and Send all, warning when the Canceled confirm opens. Every other `sensoryFeedback` in
  the app is removed (Talk currently ticks on every phase change; that goes).
- k. The input bar rides the keyboard (`safeAreaInset(edge: .bottom)`), the chat stays pinned to
  the newest message while the keyboard opens and closes.

Proof
- l. Pieces 3 and 5: simulator videos (`xcrun simctl io recordVideo`) of each transition both ways
  plus one interrupted mid flight, in `docs/design/progress/`. The DEBUG fixture mode has a scripted
  driver (launch argument) that taps the switch on a timer and feeds a fake level, so the videos are
  repeatable.
- m. The bar lives in its own view reading the level through `TimelineView`; the rest of Talk does
  not observe the level. Checked with the Instruments SwiftUI template (body update counts) on the
  simulator. Dropped frames are only meaningful on hardware: the Animation Hitches run needs your
  phone connected to this Mac, and I will report the simulator result and say plainly that the
  device run is still owed if it is not.

Talk interaction rules (binding for pieces 3 and 5, added Nov 28; each row has a UI test)

| # | State or event | Tap or event does | UI test proves |
| --- | --- | --- | --- |
| T1 | Ready | Tap starts listening. Nothing ever starts listening on its own from Ready. | Ready stays Ready for 10 s untouched; one tap gives Listening. |
| T2 | Listening | Tap is "I am done talking": if any speech was captured, it is sent now (no waiting out the silence). If nothing was captured, back to Ready. Only a long press (T5) discards captured speech. | With fake speech captured, a tap sends exactly those words and goes to Thinking. With nothing captured, a tap gives Ready and the fixture records no chat request. |
| T3 | Thinking | Tap stops waiting for that turn and starts listening again. The word cancel never appears in the UI for this. When the earlier turn finishes on the Pi, it lands in Chat and Talk shows a brief note that it finished. | State Listening; the earlier reply is never spoken; it appears in Chat; the note appears when the fixture finishes the turn; no UI text contains "cancel". |
| T4 | Speaking | Tap cuts the voice off at once and starts listening again. | Player stopped within one frame; state Listening. |
| T5 | Any state | Long press stops everything and returns to Ready, with a soft haptic. | From each of the four states, long press gives Ready, mic closed, voice stopped. |
| T6 | Speaking ends | Listening starts by itself. No speech for `Theme.Talk.idleTimeout` (8 s, the one place to tune it) returns to Ready. | After the fake voice ends, Listening; after the timeout with silent fake mic, Ready. Test shortens the timeout through a DEBUG launch argument. |
| T7 | Speaking | The mic is closed the whole time. Interrupting is by tap only. | Fake mic reports closed for the whole of Speaking. |
| T8 | Leaving Talk (Chat, Today, Menu) or app to background | Returns to Ready and releases the mic. | Each exit from Listening and Speaking gives Ready with the mic closed on return. |
| T9 | Hit area | The whole Talk area below the header is the tap target, not only the bar. | Taps at the top, middle and bottom of the Talk area all act. |

What T3 can and cannot do: there is no cancel route, and a turn that reached the Pi always
finishes there (its tools run, and its reply is saved to history and shows in Chat). So a tap in
Thinking stops Talk waiting for it, never speaks it, and listens again. Nothing happens silently:
when that earlier turn finishes, Talk shows a brief note for about 4 s (`Theme.Talk.noteDuration`),
"Earlier request finished. The reply is in Chat." The stream does not say which tools ran or what
they changed (it carries only progress lines such as "Checking your calendar", the reply, and a
receipt when an approval was created), so the note cannot say "added 1 task". It shows the note for
every abandoned turn that finishes, adds the receipt line when there is one, and says "Earlier
request did not finish" with the warning symbol when the Pi reports an error. The missing tool
summary is in the backend gaps. If he speaks before that
earlier turn finishes, the new words are held and sent the moment it does, because the Pi takes one
turn at a time; the bar shows Thinking until then. A real cancel is listed in the backend gaps.

T6 changes behavior that exists today (after an answer Talk used to wait for a tap). He asked for
it on Nov 28. T2 keeps today's tap to send.

How the end of his speech is found today, and what T6 adds: on the phone only. `SpeechService`
restarts a silence timer each time the on device recognizer returns new words, and stops after
1.2 s of no new words in Talk (2 s for the Chat mic). The Pi does no silence detection. That timer
only starts after the first words, so a listen with no speech at all stays open with no end. T6
therefore adds one phone side timer, `Theme.Talk.idleTimeout` (8 s), that starts when listening
starts and returns to Ready if no words have arrived by then. The 1.2 s end of speech wait stays
and moves to `Theme.Talk.endOfSpeech` so both live in one place.

The haptics list in j gains the soft long press haptic from T5.

Glass (spec addition, Nov 28)
- Floating controls (Today, Menu, the switch, the message bar, round back buttons) are real iOS 26
  glass, and nothing else is; content is matte; the light bar never gets glass. The pinned approval
  card is the solid approval card and the scroll area is inset above it. Headers and the message bar
  have no opaque background and content scrolls under them, fading out at both edges so no bright
  text or cyan shows through. The switch's selected segment is neutral; cyan fill only on primary
  actions. Largest text: no mid word wraps, button pairs stack, the switch caps its own text size.
  Light outline SF Symbols only. Reduce Transparency gives the matte surface. Checked in
  every piece with a screenshot of content scrolled under the glass and one with Reduce
  Transparency on.

Mockup corrections (Nov 29; the spec section of the same name wins over any mockup)
- Talk and Chat (piece 3): the bar and its glow are drawn above all content during the travel and
  never pass over readable text; the marker slot leaves room for it. UI test: at sampled frames of
  both transitions, the bar's frame does not intersect any message text frame.
- Approvals follow up card (piece 4): the confirm replaces the Completed, Canceled, Skip for now
  row; Go back restores it. UI test: the row's buttons and the confirm's buttons never exist on
  screen at the same time, before, during and after the swap, and Go back brings the row back.
- Unlock (piece 5): the greeting and status line appear only after the enclosure has faded; no
  prototype replay or preview controls. UI test: the greeting is not hittable or visible while the
  enclosure is on screen, and its frame never intersects the enclosure's.
- Copy: reminder drafts read only, Today's button "Add a task", Lethanial everywhere including
  Settings, Ready line "Tap anywhere to talk".

The app targets iOS 26 only (changed Nov 29): no fallback for older versions.

Also every piece: Reduce Motion gives crossfades only and no loops; Dynamic Type up to
accessibility3 without clipping; every touch target at least 44 points; system sheets, alerts and
keyboard left at their iOS 26 default look.

## 5. What the spec asks for that the app or API cannot do (hidden, not invented)

1. **Chats list and New chat.** No threads on the backend. Menu, Chats shows History grouped by day
   (one row per day, opening that day's log). "New chat" is hidden.
2. **Memory topic chips.** `category` exists on memories but can be null. Chips are built from the
   categories actually present; if fewer than two distinct ones exist, the chip row is hidden. "Saved
   in October" is not possible: there is no `created_at`. The caption shows the category only.
3. **Today schedule.** `GET /calendar/events?days=N` starts at the start of today, so past days
   cannot be read. The week strip shows today and the next six days, not the past week in the mockup.
   Tasks come from `GET /tasks/overview` (today plus the next few days); days beyond that show
   schedule only. "Add a task or event" becomes "Add a task" (the existing sheet); there is no
   create event route.
4. **Approvals, Earlier.** `GET /approvals` returns pending only. Earlier shows only requests
   decided in this app launch, each refreshed through `GET /approvals/{id}` to show the Mac's real
   result line. It is empty after a relaunch.
5. **Reminder review (Batch2).** There is no route to edit a draft, and no approve all; the app
   says one tap, one request, on purpose. See decision 1 below. "3 people" is not in the payload;
   the caption shows the chat name and time only. "Expires in 2 hours" uses each request's real
   `expires_at` (the soonest).
6. **Nightly review, "Tomorrow's must dos" and Confirm plan.** No structured plan route. The card
   is hidden; the plan stays in the conversation. Close maps to the existing close and summarize.
   The progress bar is computed from today's task rows as the spec says.
7. **Settings rows with nothing behind them.** "Voice: Victoria" (no voice choice route), "Location:
   city for weather" (only Home presence exists), "Calendar: 3 calendars", "Tutoring", "Health:
   Oura, Hevy" (only Apple Health exists), "backed up last night" (status has no backup field).
   Each existing row moves into the four groups; mockup rows with no function are hidden. "Talk
   opens first" is new but local only (`@AppStorage`).
8. **Unlock "Connected to your Pi".** Status needs a login, so before Face ID it cannot be known.
   The line is hidden until it is true, then shown in the greeting area.
9. **"Needs your tap" in Talk and Chat.** Chat has no approval tied to a message. The card shows
   the newest pending approval from `GET /approvals`, pinned above the input (Chat) or above the
   hint (Talk), using the same approve and skip calls. A follow up question there opens Approvals
   rather than answering inline.
10. **Talk "Ready: just start talking".** Talk opens in Ready and listens only on a tap
   (decision 4 and T1). After Nova answers it listens again by itself (T6); there is no voice barge
   in (T7). Ready copy is "Tap anywhere to talk".

## 6. Decisions (approved Nov 28)

1. **Reminder review: option (a).** Read only drafts, Skip on each, one Send all. Send all approves
   only the drafts shown and not skipped at that moment, and its label carries the count ("Send all
   3"). If any one approval fails, the screen names it and leaves it waiting. This exception to one
   tap, one request applies to reminder texts only, never to Evallo changes.
2. **Greeting:** Lethanial, per `CLAUDE.md`, never a nickname.
3. **Colors:** one cyan. MILES events cyan, other calendars muted grey, done ticks cyan. Failures in
   words, never red, shown with a warning symbol (`exclamationmark.triangle`) in primary text color
   so they stand out from muted text. The `CLAUDE.md` color rule is updated to match.
4. **Mic:** Talk opens in Ready. Listening starts only on his tap, never on its own, including on
   unlock and on returning to Talk. "Talk opens first" is the only related setting.
5. **Instruments on the phone:** ask him when the run is reached after piece 3 and after piece 5.
   Everything else proceeds without him.
6. **Fixtures:** `-novaFixtures` sits entirely inside `#if DEBUG`, so the code does not exist in
   Release builds. Made up first names only. It never touches the real server.

Builders: Opus builds pieces 1, 3 and 5; Sonnet builds 2, 4 and 6. Each piece gets a Claude review
loop; Codex only if a piece fails two rounds. Every hidden item is listed, one line each, in
`docs/work/nova-redesign-backend-gaps.md`, the backlog for the backend lane. None of it is built here.

## 7. Contract review answers (Codex, Nov 28)

1. **Unknown outcome is not failure.** A rejected call (the Pi answered 4xx) rolls back with its
   message. A timeout or lost connection is "unknown": the card stays locked as "Checking", reads
   `GET /approvals/{id}`, and settles to whatever the Pi has. If that read fails too, the card says
   "Not sure this went through. Pull to check." and offers no resend button. A request id that is
   unresolved is locked app wide (one in memory set), so Talk, Chat, Approvals and Batch cannot send
   it twice.
2. **Send all, if you choose (a).** The tap authorizes exactly the drafts shown and not skipped at
   that moment. They go one at a time in list order; a failure or expiry on one does not stop the
   rest. Each draft shows its own result (Sent, Expired, Failed with reason), the button becomes
   the summary ("2 sent, 1 expired"), and anything still pending stays actionable. Haptic success
   only if all were sent. If you choose (b) there is no Send all and no batch haptic.
3. **Who owns the mic.** One owner at a time. Talk holds capture only while Talk is the visible
   mode, the app is active and no screen is pushed over it. Switching to Chat, opening Menu or
   Today, locking, or backgrounding ends the Talk turn and releases the mic; a reply already sent
   still finishes on the Pi and lands in Chat, as today. Coming back to Talk always starts in Ready (decision 4, T8). Chat's mic button only works
   while Chat is the visible mode. Denied permission shows a line under the bar with a button to Settings. An audio
   interruption (a call) ends the turn and returns to Ready.
4. **Routes across unlock.** `PushRouter` already holds a delivery until its screen says it is up;
   `HomeShell` takes over that role from the tab view, after unlock, and only after the unlock
   transition ends. A second route while a sheet is open replaces it (the newest tap wins, as now).
   An approval that is already resolved opens on its settled state, as now.
5. **Read failures.** Each section (Today schedule, Today tasks, every list) has four states:
   first load (placeholder), loaded, empty (its own words), failed (a line with Try again). A failed
   refresh over cached data keeps the data and shows a small "Could not refresh" line. Caches clear
   on logout and on any 401.
6. **Bar with no marker.** Empty chat or history still loading: the bar rests as a marker at the
   start of the empty area where the first reply will appear. If the newest Nova message is
   scrolled off screen, the bar travels to the bottom edge of the thread and rests there, and goes
   to the message if you scroll back. The switch never scrolls the chat.
7. **Which timings bind.** The spec's numbers bind: bar travel 650 ms on cubic bezier .3 .8 .3 1,
   Chat fade in after 350 ms and Talk fade in after 400 ms, the unlock staging (600 ms light, 500 ms
   delay, 900 to 1200 ms enclosure, header at about 1300 ms), loops 4 s, 0.9 s, 1.1 s, 1.3 s. They
   live as named values in `Theme.Motion`. The only substitution: when a transition is interrupted,
   the reversal starts from the current position with the same curve for the remaining distance,
   rather than finishing first. Springs are used for direct manipulation (switch pill, card
   expansion, rows) where the spec gives no timing.
8. **Nightly progress.** Counts today's task rows from `GET /tasks/overview` (the Pi's day, the
   same rows Today shows). Done over all. Zero tasks: the bar is hidden and the line says "No tasks
   today". Fetch failed: "Could not load today's tasks". Recomputed on every load, after any task
   finish, and when the Pi's day changes.
9. **Icon.** You chose option 1 (the lit bar alone on graphite) on Nov 28. Recorded.

## 8. Out of scope

Backend, the Mac, push payloads, any route, `main`. No commit trailers. README and `CLAUDE.md`
changelog updated in the same commits as the visible changes, as the repo's README rule requires.

## 9. Merge blockers (added Nov 29)

`design/nova-d` does not merge into `main` until every item here is done.

1. **Today parity.** Its own piece, built after the Tasks overhaul's Nova changes land on Nova
   `main`, so main's task editing is copied into Today once. Today must match main's Tasks tab:
   rename by tapping the title, delete, repeat (the repeat sheet and its badge), the five second
   undo toast, reading and show links, 44 point targets on the badge and link buttons with the title
   tap on its own line (the tap to edit fix, c41099f), and the repeat choice in the add task sheet.
   Until then main's `TasksTabView` stays in the branch, unreachable from the shell, so nothing is
   lost in the rebase. The NovaUITests tap to edit tests move to Today in that piece.
2. **No push until the strings are scrubbed** (see the handoff): personal strings in the mockups and
   spec replaced, history rewritten, every commit rescanned.

Scope moves (Nov 29): the "Needs your tap" card in Talk and Chat (gap 9) moves to piece 4, built on
one approve and skip engine shared with Approvals. Piece 3 leaves its space.

## 10. Clarifications from piece 3 (Nov 30)

Decisions made while building Talk and Chat, from the reviews. Each is the safer reading of the
contract; he can reverse any of them.

1. **T8, leaving mid sentence.** Words he has not finished (no tap, no end of speech wait) are never
   sent. Leaving Talk, or the recognizer failing, puts them in Chat's message box, unsent. Utterances
   he did finish and that are held behind an earlier turn still go, one at a time.
2. **Held utterances stay separate turns** and go in order; only the last is spoken.
3. **A dropped stream is an unknown outcome**, not a failure: Talk says the request may have gone
   through and to check Chat, and nothing held is sent after it (it goes to Chat's box).
4. **T5 takes back a voice turn still waiting on the phone** behind a typed turn. Once it has gone
   to the Pi it finishes there, as before.
5. **Chat to Talk is the forward trip played backwards in time** (the same 650 ms; the curve
   mirrored, ending where the forward run's last fade ends). With the forward curve played forward
   the bar would leave the mark column while Chat's text was still readable. A switch mid flight
   reverses from where the bar is, for the distance left (7.7): toward Chat on the travel curve,
   toward Talk on the return curve; the side leaving hides quickly and the side coming back shows
   at once only if it is still visible.
6. **The bar's path:** across at Talk's height to the mark column while shrinking, then down or up
   the column. Message text starts right of the column, Talk's words have faded before the bar
   drops through their band, and Chat's appear after it is in the column.
7. **Reduce Motion:** the side leaving fades out, then the other fades in; the bar does the same in
   place. No travel, no loops.
8. **Listening shows "One moment" until the mic is really open**, so no first words are spoken into
   a mic that is not yet hearing. Warming the audio session while Talk is visible (4i) is not done:
   activating it would duck other audio while he is not talking. The phone run measures the delay.

## 11. Clarifications from piece 5 (Nov 30)

Each is the safer reading; he can reverse any of them. Details in the handoff, "Piece 5".

1. **Home arrives at 1400 ms**, not "about 1300": the enclosure fades until 500 + 900 ms, and the
   greeting may appear only once it has gone (mockup correction).
2. **The lit bar settles into Ready** over Home's fade; the bar is Talk's once Home is up.
3. **The unlock always lands in Talk's slot**; with "Talk opens first" off the bar then travels to
   Chat as Home arrives.
4. **A launch with a live token opens straight on Home**, with no unlock, as before.
5. **The clock starts once Home is drawing** (two screen refreshes after it is made), so no step of
   the unlock plays while the first layout holds the screen; the lock screen's controls fade then.
6. **"Connected to your Pi" follows Chat's connection state**: shown under the greeting once the Pi
   has answered since login, hidden again when a request finds it out of reach.

