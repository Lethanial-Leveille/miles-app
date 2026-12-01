# Nova redesign (direction D): handoff, Nov 29 2026

Stopped for the night after piece 2. Nothing is merged into `main`. Piece 3 has not started.

## Branches

- `design/nova-d` at `c95e747`: the plan, spec, mockups, piece 1 (with its look fixes) and piece 6.
- `design/nova-d-p2`: piece 2 on top of that, not yet merged into `design/nova-d`. Head is the commit
  that adds this file.
- Worktrees: `~/PersonalProjects/MILES-dev/worktrees/nova-design-d` and `nova-design-d-p2`.
- The main checkout `~/PersonalProjects/Nova` is on `feature/lists-tasks` with an uncommitted
  `project.pbxproj` change. It was never touched; the release terminal should sort it out.

## What is done

**Piece 1, foundation.** Theme with every token, motion value and glass value from the spec. Space
Grotesk and Inter bundled with their OFL licences. Components: pill buttons and button pairs (stack at
large text, never break a word), card, solid approval card, round icon buttons with outline glyphs,
section label, the light bar in all states, glass header and message bar with scroll edge fades, and
a DEBUG gallery. The app now targets iOS 26 only.

**Piece 6, icon.** Option 1 layers (`docs/design/icon/`) and `ICON_COMPOSER_STEPS.md`.

**Piece 2, shell.** No tab bar. Glass header with Today, the Talk and Chat switch, and Menu. Talk and
Chat stay mounted and crossfade. Talk shows the bar in Ready and never starts the mic on its own; a
tap opens the existing Talk Mode until piece 3. Menu (chats by day, search, Approvals, Memory, Lists,
Reminders, Sessions, Settings) and Today (week strip, schedule, tasks with single tap, backlog, Add a
task). Push routing and `nova://` links moved to the shell. DEBUG only `-novaFixtures` with fake data.

Two Claude review rounds per piece; no blockers left. Debug build has 0 warnings, Release build has no
fixture code, all five check executables pass.

## Untested

- **Back swipe.** The gesture is enabled and scoped to the shell's stack, but no real finger drag was
  driven. Try it on the phone. Piece 3's UI tests will cover it.
- **Dictation cover fix.** Covering Chat while dictating keeps the words as an unsent draft. Checked by
  reading the code, not by dictating.

## Open items for Lethanial

1. OK to merge `design/nova-d-p2` into `design/nova-d`.
2. The `Nova.icon` file from Icon Composer, saved to `docs/design/icon/Nova.icon`. Wiring it into the
   target is a short follow up.
3. First name in the greeting: approved, kept in one constant, `Greeting.name`.

## Next step

Piece 3, Talk and Chat with the light bar and its transitions, built on Opus, with the Talk rules T1 to
T9, the new UI test target, and one Codex review. Ask him before the Instruments run on his phone.

## Before any push of these branches

`miles-app` is public.

**Done for `design/nova-d` on Dec 1 (approved by him; not pushed).**

1. Personal strings in the mockups, the spec, the plan, the handoff, the icon steps and one compiled
   check were replaced with made up ones: a person's name, an employer, his school, an exam time, an
   absolute path holding his user name, and the nickname (now "Lethanial" everywhere). The check in
   `Tests/GreetingChecks.swift` now asserts `Greeting.name == "Lethanial"`.
2. History of `origin/main..design/nova-d` (125 commits, 5 merges, fork point c41099f) was rewritten
   with `git filter-branch` (tree and message filters, merges kept); nothing on `origin/main` changed.
   The old tip is kept as `backup/nova-d-pre-scrub-20261201`.
3. Every commit in the range was rescanned (added lines, messages, file paths, branch names): no
   old strings, emails, phone numbers, course codes, calendar ids or tokens. The only hits for the
   user name are hunk headers quoting `README.md` context that is already on `origin/main`.
4. The Debug build and `GreetingChecks` pass.

Still holding the old strings (local only, do not push them): the backup branches and
`design/nova-d-p1`, `-p1b`, `-p2`, `-p3`, `-p4`, `-p5`, `-p6`, `-backend` and `-today`. Delete or
rebuild them from `design/nova-d` before any of them goes to the remote. Images were not OCR'd; the
screenshots in `docs/design/progress/` come from the fixture UI, and `docs/design/icon/*.png` are
renders of the icon SVGs with no text.

Before a push, scan the new commits again the same way.

## Separate issue: family names on main

`Nova/Services/TalkSession.swift` on `main` holds real family names used as speech hints. Plan: move
them into a local file that git ignores and load it at runtime, with the app working without it. He
will decide whether `miles-app` goes private.

## Piece 3: Talk and Chat (Nov 30), approved and merged

Branch `design/nova-d-p3` (worktree `nova-design-d-p3`), merged into `design/nova-d` on Nov 30 after
his phone check ("This is better... I'm ready to move on").

**Phone runs.** Run 1 (Instruments SwiftUI + Hitches, iOS 27.2.1, iPhone 17 Pro): three stalls of
about 1.1 s at mic start, otherwise single dropped frames. Fix: the audio session and engine start
on a background queue (`AudioRig`). Run 2 was his own hands on test, no Instruments recording, so
the fix is confirmed by feel, not by a trace. After run 1 he asked for the Talk words to his spec
(live words small and dim, her reply as two line captions, bar pulls in for him and out for her,
real waveform, a Talk captions switch in Settings); built in afda314 with `TalkCaptionsChecks`.
His phone is back on Nova main (c41099f, Release).

**Built.** Talk lives on the home screen (TalkView and Talk Mode are gone). The rules T1 to T9 are one
pure function (`TalkRules`), carried out by `TalkSession` through a `TalkMic` and a `TalkVoice`. One
light bar for the session (`BarLayer`) travels between Talk's slot and the mark beside Nova's newest
message (`BarTravel`). Chat restyled to Chat2: raised bubbles, Nova's lines with their marks,
timestamps, the glass message bar. The "Needs your tap" card is piece 4; its space is kept.

**Proof.** 8 check executables pass (new: `TalkRulesChecks`, `BarTravelChecks`). 24 UI tests pass
(14 Talk: every rule, unsent words, a queued turn taken back, the bar never over readable text on
settled and mid flight switches, only the bar redraws for the level; 10 tap to edit). Debug and
Release build with no new warnings; Release has no fixture or fake code. Screenshots and three
recordings (switch both ways and mid flight, one Talk turn, Reduce Motion) in
`docs/design/progress/piece3/`.

**Reviews.** Two Claude rounds and one Codex adversarial review (run at 80 percent of the weekly
Codex allowance, with his OK). Every blocker fixed; the decisions are in plan section 10.

**Owed to the phone (cannot be done on the simulator).**
- Instruments: the SwiftUI instrument and Animation Hitches do not run on the Simulator in this
  Xcode. Record both on the phone through one Talk turn and a few switches.
- The real mic and voice: the fakes drive every rule, but the first real tap (permission alert),
  the time from tap to the mic hearing, end of speech after 1.2 s, cutting her off, and a call
  interrupting all need a real run.
- Back swipe on a pushed screen (still untested from piece 2).

**Known limits.** The overlap check measures the bar's capsule, not its glow. The T4 test proves the
voice stopped by the next tenth of a second, not within one frame (the code stops it first thing on
the tap). The Talk speech hints still hold real family names (separate issue, below).


## Piece 4a: Approvals, one engine (Nov 30), built, awaiting review

Branch `design/nova-d-p4` (worktree `nova-design-d-p4`), from `design/nova-d` at e85d80f. Half 4b
(Memory, nightly review, Settings, the screens with no mockup) is not started.

**Built.**
- `ApprovalEngine` (owned by `HomeShell`, passed down as an environment object) is the one place that
  approves, skips or answers. Approvals, the reminder review, the pinned card in Talk and in Chat and
  the push sheet all use it. The decisions are `ApprovalLogic`, a pure type: a 4xx rolls back with
  the Pi's words; a timeout or lost connection locks the card as "Checking", reads
  `GET /approvals/{id}` and settles to what the Pi has; if the read fails too it says "Not sure this
  went through. Pull to check." with no resend. Unsettled ids sit in one lock set for the whole app.
  Decided requests are kept for Earlier (this launch only) and refreshed for the Mac's result line.
- Approvals2 restyle (`ApprovalsView`): waiting cards, Earlier, follow up questions with their own
  options, Canceled's confirm in place of the row (never both on screen), push routing kept.
- Batch2 (`ReminderReviewView`, new, no new route): pending `imessage` approvals only. Reached from
  the "N reminders, Review drafts" card in Approvals (shown when two or more texts wait).
- The "Needs your tap" card (gap 5.9): newest waiting request, pinned above the hint in Talk and above
  the message bar in Chat, solid, fades in place. A follow up question opens Approvals.
- Fixtures: five waiting requests (Evallo change, follow up, three reminder drafts), with outcomes
  chosen by launch argument (see README, Fixtures).
- `Tests/ApprovalEngineChecks.swift`, `NovaUITests/ApprovalsUITests.swift` (9 tests), and one more
  Talk test (`testBarNeverCrossesTheApprovalCardText`). The Talk rule tests now launch with
  `-novaFixturesNoApprovals` so no card sits in their Talk area.

**Decisions I made (each the safer reading).**
- Skip in the review is the real skip route through the engine (one request, one tap), not a local
  mark: a local mark would leave the request waiting and forgotten on the Pi.
- The review caption is "Expires 11:58 AM" under the chat name: the payload has no session time and no
  member count, only `expires_at`.
- Two or more waiting texts become one "Review drafts" card in Approvals; one stays an ordinary card.
- The review's title is "Reminder drafts" (the mockup's "Tomorrow" would be a guess at the date).
- A row's "Sent" means handed to the Mac ("Sent. Your Mac will deliver it.") until the Mac's own
  result line replaces it.
- In Talk at accessibility sizes the pinned card is a label and one "Review" button into Approvals,
  so it never squeezes Talk's own words.
- `Theme.Talk.pinnedReserve` (168) is the height of the band above the hint the card is drawn over;
  the card is an overlay, so Talk gains no height from it (a stack row made the screen overflow
  when Chat's keyboard opened, and truncated the greeting at the largest text).
- The lock screen buttons still decide through `PushService.decide` (they run while the app may not
  be up), but it and the engine share one lock (`ApprovalLockBox`), so an in app send and a lock
  screen tap on the same request never both go out; after it the list is refreshed.

**Review fixes (Nov 30, after the first review).** Read back before any rollback; `decide` refuses
a settled request and a late answer never overwrites a settled state; Send all checks each draft
again right before it goes (a skip mid run is its own result and out of the summary, a draft held
by another path is reported as "held"); an expired request is never pinned; a push in the
foreground refreshes the list; the pinned card keeps to its band in every state (a refusal shows
the Pi's words, two lines, and "Open Approvals"; accessibility sizes are the compact card); the
card swallows taps and a 0.5 s hold, text or button, so they never reach Talk; failed and expired
lines and Earlier rows use the warning symbol, not a tick; Earlier refreshes one pass at a time;
the pinned slot says "Could not check your approvals." only when it has no data at all.

**Known limits.**
- `APIService` turns any non 2xx answer that carries a reason into `.rejected`, 5xx included, and
  Tasks depends on that, so it is left alone. The engine therefore believes neither a refusal nor a
  silence: on `.rejected`, `.notFound`, any `.serverError` or no answer it reads the request back
  once. Not pending: it settles to the Pi's status (the words come from the status, not from the
  button tapped). Still pending: it rolls back with the Pi's words (408 and 429 count as no answer,
  so our own words). The read failing: "not sure", locked.
- The unsure state's "Pull to check" is the pull to refresh in Approvals (also rechecked on every
  refresh); Talk and Chat show the same words and a button into Approvals.
- The pinned card in Chat shrinks the thread by its height when it appears (the spec's inset), so the
  thread moves; only the card itself fades.
- No Codex review has been run on this half; Claude's review is next.
- Owed to the phone: the real mic with the card showing, the success haptic, a real 4xx and timeout.

**Proof.** All checks in `Tests/` pass (10, one new). Debug and Release build with no new warnings;
Release has no fixture strings. Screenshots, normal and accessibility3, in
`docs/design/progress/piece4/`: Approvals, Approvals with Earlier, Reminder review, the pinned card in
Talk and in Chat.

## Piece 4b: Memory, nightly review, Settings, the screens with no mockup (Nov 30), built, awaiting review

Same branch `design/nova-d-p4`, on top of 4a (f2f7d1c).

**Built.**
- Memory2 (`MemoriesView`): search, "Nova noticed, keep it?" (Keep, Discard, Change the wording; a
  pending memory near a stored one shows it with Replace it, Keep both, Discard), topic chips
  (`MemoryTopics`, pure: hidden under two distinct categories, case insensitive, All first), possible
  duplicates (Merge, Keep both, Keep one with the tap to choose), the known memories with the category
  only as caption. `MemoryDetailView` and `MemoryEditor` restyled; the editor, merge and history work as
  before.
- Night2 (`SessionView`): Chat like thread, glass header with Close (the existing close and summarize),
  glass reply bar. The live bar (`NightProgress`, pure) counts today's rows from `GET /tasks/overview`,
  the first day, the rows Today shows. `TasksTabState.heading` carries a finish or reopen the Pi has not
  answered yet, so unticking lowers the bar at once. Reloaded on open, on return to the app, after each
  reply and at each 4am. Zero tasks: bar hidden, "No tasks today". Failed read: "Could not load today's
  tasks" with Try again. "Tomorrow's must dos" and Confirm plan are not drawn (gap 5.6). The Pi's saved
  opening line may still say a stale "Today 1/x" (the fixture does, on purpose); the bar is the number.
- Settings2: You (name, Log out), Nova (Talk opens first, Talk captions, Auto-send on stop, test
  notification, Memory, Approvals, Lists, Reminders and timers), Connections (Your week, Home, Apple
  Health), System (Pi status, Diagnostics, About). Mockup rows with nothing behind them are not drawn
  (gap 5.7). No bedtime fields.
- Restyled with the same tokens and components: Conversation log, a day's log, Lists and a list,
  Reminders and timers, Your week and the event editor, Diagnostics, Problem (error push), Sessions.
  Same data, same actions.
- `ScreenCache` (owned by `HomeShell`, in memory only): the last result of Memory, a memory's history,
  Lists, Reminders, Sessions and Diagnostics, so a return visit shows it at once. History and its day
  screens use Menu's own history, and Your week uses Today's schedule store. `Fetched` moved to its own
  file. `SectionBody` and `EmptyLine` carry the four states of 7.5 (placeholder, data, own words when
  empty, reason with Try again; a failed refresh keeps the data with "Could not refresh").
- New route `ShellRoute.session(Int)`, so Sessions pushes a session on the shell's stack (it was a
  destination link). Push sheets are unchanged.
- Fixtures: memories in three categories plus one with none, one pending, a duplicate pair, memory
  approve, delete, dismiss and history routes; the nightly review with a three message conversation;
  `-novaTasksDone`. Start screens `night`, `system`, `day`, `memorydetail`, `listdetail`.
- Checks: `NightProgressChecks`, `MemoryTopicsChecks`, `ScreenCacheChecks`. UI tests:
  `NovaUITests/Piece4bUITests` (4).

**Decisions I made (each the safer reading).**
- The old lists' swipe actions became visible buttons or a long press: Cancel on each reminder, Change
  the wording on a pending memory, Delete in a memory's own screen (asks first) and on its row's long
  press. A swipe cannot work in a card on a scroll view, and every action must stay reachable.
- Memory search and the chips work on the memories loaded so far (50 a page); a "Show more" row and a
  line "N of M loaded memories match" say so.
- The progress bar counts `overview.days.first`, the Pi's today, never the later days or the backlog.
- Settings "Signed in" does not say "with Face ID": the app cannot tell a Face ID login from a password.
- Pi status is its own row that checks again on tap, beside Diagnostics, so no old row is lost.
- The nightly screen's old light haptic on each reply is removed (plan rule j: haptics only for the
  listed moments).
- No red anywhere: the delete confirmations use plain buttons, as before.

**Review fixes (Nov 30, after the first review of 4b).**
- The nightly bar reloads on every ending of a session turn (`SessionService.turnCount`, bumped in
  `send`'s defer: done, failure, thrown, dropped stream), not only after a done reply.
- The zero tasks state shows "Could not refresh" when a refresh failed, like the counted one.
- A finish the Pi took stays in `TasksTabState.heading` when the read after it fails (the bar keeps the
  new count while the refresh is marked failed); the next good read clears it. A cancelled read
  (`CancellationError`, `URLError.cancelled`) is not a failure.
- Memory: a chip or search that matches none of the loaded rows while more remain says "None of the N
  loaded memories match" with a Show more row. Edit in a memory's screen works when its history failed
  to load (it falls back to the wording it was opened with). A row's long press Delete asks first, like
  the detail screen.
- `ScreenCache.update` bumps the slot's generation, so an older read in flight cannot bring back a row
  an edit just removed (checked in `ScreenCacheChecks`).
- List insert and remove springs (Memory, Reminders, Sessions) crossfade under Reduce Motion.
- Home, Apple Health and the test notification use the warning symbol when their line is a failure.
- Tests: the T7 probe read is one snapshot a turn (phase and mic from the same read). The rejected card
  test failed once because a decided card is retired after the 1.6 s dwell and the next request is
  pinned in its place, which changes the card's text and frame while the bar's crossing is sampled.
  The card tests now wait until the pinned card's identifier, label and frame have held still for 2.2 s
  before crossing; what they check is unchanged.

**The 4am rollover** is computed on the phone, in the phone's own time zone (`NightProgress.nextDayStart`).
If it differs from the Pi's day, the reloads (on open, on return, after each turn) and the Pi's 409
`day_changed` on a tick cover the mismatch.

**Known limits.**
- Memory chips come from loaded pages only, so a category with its only memory on page two shows up
  after "Show more".
- The error push screen (Problem) has no start screen, so it has no screenshot.
- The nightly screen's failed fetch of the session itself shows no progress (the app does not yet know
  the session is a review); the tasks failure path is covered by the pure check and the code.
- Not run: the real Pi, the phone.

## Piece 5: Unlock (Nov 30), built, awaiting review

Branch `design/nova-d-p5` (worktree `nova-design-d-p5`), from `design/nova-d` at 581cb51 (pieces 1 to 4
and 6 merged).

**Built.**
- `UnlockView.swift` replaces `LoginView` (deleted). `UnlockGate` is the root: the lock screen
  (`UnlockStage`: the desk enclosure with the bar asleep in it; `UnlockControls`: the wordmark,
  "Unlock with Face ID", "Use password") or Home. Face ID is asked for as soon as the lock screen shows,
  as before. The password sits behind "Use password" with every old behaviour: Unlock disabled while
  empty, busy while it runs, the Keychain copy for Face ID saved as before, "Use Face ID" back.
  Failures are said in words beside `exclamationmark.triangle` in primary text, never red.
- The bar sleeps exactly where Talk's bar lives: the stage lays out an invisible copy of Home's header
  (`HomeShell.headerRow`) and places the bar with Talk's own rule (`TalkHome.barTop`), ignoring the
  keyboard. On success the stage and Home swap in the same frame with no animation, and Home's one
  `BarLayer` draws the bar from then on, with the same enclosure (`UnlockEnclosure`) under it.
- The enclosure transition runs in Home on one clock, `UnlockTimeline` (pure, with
  `Tests/UnlockTimelineChecks.swift`; numbers in `Theme.Motion`): the bar lights over 600 ms
  (asleep to lit, `Theme.Bar.lit`, mixed frame by frame inside `LightBar`), the enclosure fades over
  900 ms and grows to 1.25 over 1200 ms after 500 ms while the bar stays put, then the header, the
  greeting and "Connected to your Pi" fade in over 700 ms from 1400 ms while the bar settles into
  Ready. The lock screen's controls fade over 400 ms as the clock starts. Reduce Motion: the same
  order as 300 ms crossfades, nothing grows, no loops.
- The clock starts two screen refreshes after Home is made (`DisplayFrames`, a display link): Home's
  first layout holds the main thread for a moment on the simulator, and a clock started at once played
  the first half of the unlock unseen.
- Routes across unlock (7.4): `HomeShell` calls `PushRouter.tabAppeared` only after the unlock's last
  fade (at once on a launch already signed in); `nova://sessions` waits the same way. The newest tap
  still replaces an open sheet, and a decided request still opens on its settled card.
- "Connected to your Pi" (gap 5.8): never on the lock screen; under "Tap anywhere to talk" in Talk's
  Ready once `ChatService.connection` is online (the status read Chat makes when Home comes up, or a
  turn that went through), hidden again when a request finds the Pi out of reach.
- Nothing opens the mic on unlock (6.4, T1): Talk is in Ready and Home cannot be touched until the
  enclosure has gone.
- Fixed on the way (it was on `design/nova-d` since piece 4): the push sheet was attached outside the
  shell's environment objects, so a tapped approval push crashed Approvals reading its engine. The
  sheet is now handed the same stores. The UI tests found it.

**Light bar on live mic and output level (what was already there).** Piece 3 already drives the bar
from his mic level while listening (`SpeechService` input tap through `TalkSession.level`) and from her
voice while speaking (a tap on `VoicePlayer`'s main mixer, so the bar follows what is actually played),
with the reflection waveform and the inward and outward looks, read once a frame inside `LightBar`'s
own `TimelineView`. Nothing was missing against the spec, so nothing was added there.

**Fixtures (DEBUG only).** `-novaUnlock` starts on the lock screen; `-novaUnlockFaceID match|fail|real`
(`real` is the system prompt, matched with the simulator's notification), `-novaUnlockDelay 1`, a made
up password that opens only the fixtures (`FixtureUnlock.password`), `-novaPushRoutes
"approval:13@0,session:3@9"`, and `-novaReduceMotion` (the unlock, the bar and the shell read it with
the system setting through `MotionPreference`). The Talk probe gains the unlock's stage, where the bar
slept and where Talk's bar is, frames sampled, layouts that moved the bar, frames with the enclosure
and Home both showing, text crossing the enclosure or the bar, the enclosure's largest scale, and push
sheets shown early. With a sheet up the probe rides in the sheet too.

**Decisions I made (each the safer reading).**
- Home arrives at 1400 ms, not "about 1300": the enclosure is still fading until 500 + 900 ms, and the
  mockup correction says the greeting appears only once it has gone.
- The bar settles from lit into Ready over Home's own fade; the mockup leaves it lit, but in the app the
  bar is Talk's and Ready is what Talk shows.
- The lit bar holds still (no breath) until it settles: the mockup's lit bar is static.
- With "Talk opens first" off, the unlock still lands in Talk's slot and the bar then travels to Chat as
  Home arrives, so the bar never jumps.
- A launch with a live token still opens straight on Home with no unlock (as before; `AuthManager` did
  not change when a login is needed).
- The quiet Face ID at launch stays quiet on failure, as before; the button says why it failed.
- The password field keeps what was typed after a refusal, as before.
- The controls fade as the clock starts rather than at the swap, so the fade is seen.

**Proof.** All 14 check executables in `Tests/` pass (one new: `UnlockTimelineChecks`). Debug and Release
build with no new warnings; the Release app has none of `novaUnlock`, `FixtureUnlock`, "open sesame",
`novaFixtures`, `novaReduceMotion`, `novaPushRoutes` or `UnlockRecorder`. NovaUITests has 48 tests (5
new in `UnlockUITests`). Two full runs on 29ac275: run A 46 passed, 2 failed
(`TalkRulesUITests.testBarNeverCrossesTheCardTextAtTheLargestTextSize`,
`TalkRulesUITests.testT2TapSendsExactlyTheWordsHeard`); run B 47 passed, 1 failed
(`TasksTapToEditUITests.testTapRow3TrackTitleShowsNoteOnRow3Only`). The five unlock tests passed in both
runs. None of the three failures is in code piece 5 touched; see "Flaky tests" below. Screenshots
(lock screen, the Face ID failure in words, Home after the unlock; normal and largest text) and two
trimmed recordings (`unlock.mp4`, `unlock-reduce-motion.mp4`) in `docs/design/progress/piece5/`. The
password refusal screenshot is missing: the secrets hook blocks reading any file whose name contains
"password", so it could not be checked and was not added.

**Flaky tests (found while proving piece 5).**
- `testBarNeverCrossesTheApprovalCardText` and `...AtTheLargestTextSize` (piece 3's crossing check). The
  recorder times each side's fade from the moment `switchTo` runs, but the drawn trip starts at the first
  frame SwiftUI commits after it. When the main thread stalls after a tap, the model says Chat's text is
  already showing while the drawn bar is still leaving Talk (Chat's drawn fade is held back by the same
  stall), and it counts crossings that are not on screen. Evidence from the new probe fields: in the
  failing runs the crossing came on switch 1, 2033 ms after the tap, with the bar still nearly full size
  at Talk's height (`first=s1@2033ms_bar=84.0,174.4,223.5x9.8`), and in the largest text failure the
  slowest trip started 907 ms after its tap; in the nine passing runs the slowest trip start was 133 to
  198 ms. The rate follows how loaded the Mac is (it failed 3 in 4 while the disk was nearly full, 1 in 8
  afterwards, and 1 in 3 on base 581cb51), not piece 5: piece 5 changes nothing on the travel or the
  fades. Fixed after the review (ee944c8): the recorder now times both sides' fades from the frame the
  switch reached the screen (`BarTravelRecorder.drawn()`, the first draw of the bar layer after the
  switch, where SwiftUI starts the trip and the fades together). The travel, the fades, the readable
  threshold and the sampling of every frame are unchanged. The probe's `commit=` shows the slowest
  switch to reach the screen.
- `testT2TapSendsExactlyTheWordsHeard` read `sent=0` right after Thinking. Most likely a race in piece
  3's test (not proven): the phase changes before the fixture has received the chat request, and the
  test reads `sent` at once. It passed in run B.
- `testTapRow3TrackTitleShowsNoteOnRow3Only` (the Tasks harness, untouched since main) timed out once
  waiting for its note.

**Owed to the phone (ask him first, decision 6.5).**
- Real Face ID through the Keychain item: a cold launch with an expired token, a cancel, and a password
  login; watch that the bar does not move at the swap and the controls fade.
- The first layout stall: on the simulator Home's first layout held the main thread for a few hundred
  ms; on the phone, check the unlock starts promptly after Face ID (Animation Hitches over the unlock).
- A real notification tapped on a cold launch while locked: it opens only after the greeting appears.
- Instruments (SwiftUI template): only `LightBar` and `UnlockEnclosure` redraw per frame during the
  unlock.

**Known limits.**
- The layouts of Home's very first pass (before anything is drawn) put Talk's slot elsewhere while they
  settle; the check counts only layouts once frames are drawing, and checks the bar ends where it slept.
  The recordings show no movement.
- A password login with the keyboard still up could reach Home before the keyboard has gone; the field
  gives up focus on submit, and Talk's area is measured without animation, but a very fast login could
  still show Talk's slot settling while the keyboard leaves.
- The overlap checks measure text frames against the enclosure's body and the bar's capsule, not their
  glows or shadow.
- With the keyboard up, the password field and its button sit over the enclosure (and on an iPhone SE
  at accessibility3, over the sleeping bar); nothing clips and nothing reaches the wordmark.

**Review fixes (Nov 30, after the Claude review of piece 5).**
- A session lost mid unlock (a 401, or the token found expired on return) left the lock screen stuck on
  "Unlocking": `isLoading` is never cleared on success, and the same controls came back. The controls now
  get a new identity every time the app locks (`UnlockGate.locks`), so they always come back fresh.
  `-novaUnlockLoseSession 0.2` loses the fixture session that long after the first login, and
  `UnlockUITests.testASessionLostMidUnlockBringsBackAUsableLockScreen` proves it (it fails with the
  identity held fixed).
- VoiceOver: the fading controls are hidden from it once Home is taking over, and `.screenChanged` is
  posted when Home appears.
- The smallest phone: on an iPhone SE simulator at accessibility3 with the keyboard up, nothing clipped
  (`lock-typed-ax3-keyboard-se.png`, `lock-refused-ax3-keyboard-se.png`). The controls now sit in a
  scroll view that only scrolls when they do not fit, with room left under the wordmark, so a longer
  failure can never push them into the header. After a refused password the keyboard now comes back (the
  field was still disabled when focus was asked for).
- The crossing recorder, as above.

**Proof after the review fixes (ee944c8).** 14 of 14 checks pass. Debug and Release build with no new
warnings; the Release app has none of `novaUnlock`, `FixtureUnlock`, "open sesame", `novaFixtures`,
`novaReduceMotion`, `novaPushRoutes`, `novaUnlockLoseSession`, `UnlockRecorder` or `BarTravelRecorder`.
`TalkRulesUITests` five times: 18 of 18, 18, 18, 18, then 17 (run 5:
`testT5LongPressFromEveryStateGivesReady`, a tap after a long press never gave Listening; not seen in
the other 4 runs or the full run). The five crossing tests had 0 overlaps in all 25 of their runs; the
slowest switch to reach the screen was 381 ms. Full NovaUITests once: 49 of 49 passed (one new test).
New screenshots: `lock-typed-ax3-keyboard-se.png` and `lock-refused-ax3-keyboard-se.png` (iPhone SE,
accessibility3, keyboard up); the iPhone 17 Pro screenshots were taken again with the scrolling
controls and look the same.

## Today parity (Nov 30), built, awaiting review

Merge blocker 1 (plan section 9). Branch `design/nova-d-today` (worktree `nova-design-d-today`), from
`design/nova-d` at 18ed0d3. Brief: `docs/work/nova-redesign-today-parity.md`.

**Built.**
- Today's task rows (`TodayView`, `TaskLine`) do everything main's `TasksTabView` did, through the same
  `TasksTabState` (same requests, the day guard, `assignment_changed`, Idempotency-Key reuse; no new
  route, no payload change): the circle, in its own 44 point button, finishes or reopens (the row says
  Sending until the Pi answers); a tap on the title, on its own full width 44 point line, edits it in
  place (Return saves, the cross puts the old title back) or on a track's task shows why it cannot; the
  repeat badge is a 44 point button that opens the repeat sheet; links are 44 point buttons; swipe right
  finishes or reopens; swipe left deletes (not a track's task) or moves an open one time task to the
  backlog; a delete, a finish or a repeat change offers Undo for five seconds, in a solid toast above
  Add a task.
- `NewTaskSheet` gains main's repeat choice (None, Daily, Days with the weekday picker; a repeating task
  has no day or due date). `RepeatSheet` (with `WeekdayPicker`) moved into its own file. Both stay system
  sheets with the app's type; errors use `NoticeLine`.
- `TasksTabView` is deleted; nothing references it. The `-NovaUITestTasks` harness shows Today on its fake.
- `TaskLinkButton` (shared with Chat) lost its monospace (spec: no monospace anywhere); same geometry.
- Fixtures (`-novaFixtures`): Reading is a track row, Stretching repeats Mon, Wed, Fri with a link, and
  rename, delete, change the days, stop a repeat, finish (with a change id) and undo all answer.
- Tests: the 10 `TasksTapToEditUITests` now drive Today unchanged; `TodayTasksUITests` (11) cover rename,
  cancel, delete with undo, the toast leaving after five seconds, no delete on a track, finish with
  undo, changing the days, stopping a repeat with undo, a track's sheet with no stop, links, and adding a
  daily task. `TodayScreenshotUITests` takes the screenshots and is skipped unless
  `TEST_RUNNER_NOVA_SHOTS_DIR` is set.

**Decisions I made (the brief was silent; each the safer reading).**
- Undo's sentence from the Pi ("Put back Call the bank.") is news, not a failure, so it shows without the
  warning symbol. `TasksTabState` gained `messageIsWarning` for this (one flag set only by a good undo);
  every other message keeps the warning symbol. No request changed.
- No red: Delete and Stop repeating are plain, not destructive buttons (as piece 4b did); the swipe
  tints are the dim cyan (finish) and greys (reopen, delete, backlog), so the white labels stay readable.
- Delete asks nothing first, as on main; the undo toast is its safety net.
- The toast sits inside the message bar above Add a task, solid surface with a hairline border (like
  the pinned approval card), so nothing reads through it; it slides with `Theme.Motion.quick`, a
  crossfade under Reduce Motion. While an undo runs the button reads "Undoing", no spinner.
- The circle's tap area is the 44 point square, so titles start 44 points in (the mockup's 38).
- The weekday circles are 36 points inside a 44 point high tap area that takes a seventh of the row,
  so seven fit across the sheet on the smallest phone; they stop growing their text at xxxLarge.
- Badges sit side by side and stack one under another when they do not fit (largest text).
- `ScheduleStore` takes an optional fetch, and `NewTaskSheet.create` is a swappable static (the same
  trick as `TaskLinkButton.open`), so the harness never reaches the network.

**Proof.** All 14 checks in `Tests/` pass (the Tasks ones with the multi source command in
`docs/tasks-day-guard.md`; `TasksEditingChecks` and `TasksDayGuardChecks` unchanged and passing with
the new flag). Debug and Release build with no warnings; the Release binary has none of
`novaFixtures`, `NovaUITestTasks`, `FakeTasksBackend`, `UITestTasksHarness`, `fake.log`, `NOVA_SHOTS`,
the fixture tasks' links or titles, and does have Today's own strings. NovaUITests twice in full: run A
61 executed, 60 passed, 0 failed, 1 skipped (the screenshot driver); run B the same. Before the full
runs, while building: `testCircleCompletesOnlyItsRow` failed once as the first test right after
install (the log stayed empty after the tap; it passed on the rerun and in both full runs, cause not
found), and `testDeleteBySwipeOffersUndoAndUndoPutsItBack` failed once on my own query (the undo
sentence is a button, since a tap dismisses it, not static text; fixed in the test). Screenshots in
`docs/design/progress/today/`, normal and `-largest-text` (accessibility3): the screen, the task rows
with the badge and link, a track's note, the undo toast, a title being edited (the simulator's
hardware keyboard hides the soft one), the repeat sheet and the add sheet's days.

**Review fixes (Nov 30, after the Claude review of Today parity: no blockers, two should fix).**
- What a task action says (409 `day_changed`, `assignment_changed`, any refusal, the Pi's sentence
  after an undo) was a List row in the Tasks section, so after an action far down the list it showed
  above rows scrolled out of view. It is now pinned in the bottom bar, above the undo toast and Add a
  task, on the same solid card as the toast, warning symbol kept, never red; a tap dismisses it.
- VoiceOver announces the undo toast ("Deleted X. Undo available for five seconds.") and every new
  message, through `TodayAnnouncer` (debug builds also hand each to the UI test fake).
- Badges and the link label keep one line until the accessibility sizes, where they wrap instead of
  truncating (the link's capsule becomes a rounded card when it wraps).
- A failed refresh no longer says it twice: "Could not refresh" shows in the Tasks section only when no
  message is pinned (the pinned message already carries the reason).
- The fake refuses Journal's finish (the last row) as a 409 `day_changed`. New UI tests:
  `testAFailureFarDownTheListShowsOnScreen` (the notice is on screen, hittable, above Add a task, while
  the list stays scrolled down at Journal; it is announced; a tap dismisses it; nothing is retried) and
  `testTheUndoToastIsAnnouncedWithUndo`. `TodayTasksUITests` now has 13.
- Proof after the fixes: 14 of 14 checks pass; Debug and Release build with no warnings and Release has
  no fixture or fake strings (`TodayAnnouncer.heard` is debug only); `TodayTasksUITests` 13 of 13;
  full NovaUITests: run C 63 executed, 2 failed (below), then after the test fix run D 63 executed,
  62 passed, 0 failed, 1 skipped (the screenshot driver). Screenshots retaken at both sizes (the
  pinned message shows in `today-editing`).
- Run C failures. `TasksTapToEditUITests.testTapRow6TrackWithLinkShowsNoteOnRow6Only` then failed 2 of
  3 alone. Cause found in the failure's hierarchy: the scroll helper only kept a row clear of the
  bottom bar, and the new 14 point announcement label in the fake shifted where one swipe lands, so
  "Listen to Show B" sat at y 125 to 169, under the glass header and week strip (which end near y 200),
  and the tap went to the header. Fixed in both Today test files: the helper now places the row
  between the header and the bottom bar with slow drags (no fling). It then passed 3 of 3 alone and in
  both full classes (23 of 23). What the tests check is unchanged. `UnlockUITests.
  testASessionLostMidUnlockBringsBackAUsableLockScreen` (piece 5, nothing here touches it) failed once
  and passed 3 of 3 on rerun and in run D: a flake, cause not found.

**Known limits.**
- No screenshot shows a pinned failure with its warning symbol (the fixtures cannot refuse one task
  without refusing all); the UI test checks it on the fake.
- While a row waits on the Pi its badges are replaced by "Sending" (as Today did before), so the repeat
  badge cannot be tapped then; its link stays.
- An edit left open (no Return, no cross) stays open while you scroll, as on main.
- Not run: the real Pi, the phone. Swipes were driven by XCUITest only.

## Backend screens: pause, schedules and the coach (Nov 30), built, review fixed Dec 1

Owner decision Nov 30: the app side of the backend phase `feature/pause-schedules-coach` goes into the
redesign. Branch `design/nova-d-backend` (worktree `nova-design-d-backend`), from `design/nova-d` at
274c96d. Brief: `docs/work/nova-redesign-backend-screens.md`. `docs/TASKS_CONTRACT.md` is copied whole
from the backend at 1808c65 (Dec 1: Hevy and coach card pushes use the `MILES_REVIEW` category, with no
lock screen buttons; first copied at ad5e7fe); copy it again if it changes.

**Built.**
- Today, at the end: a Paused section from the overview's `paused` list (title, "Paused until Fri Dec 4"
  or "Paused", a 44 point Resume). Resume is `POST /pauses/{id}/resume` with an empty body and an
  Idempotency-Key (`APIService.resumePause`, the one place). Ended: the list is read again and Undo is
  offered ("Resumed Run B"). Through an approval: Today says "Skill A comes back through a Hevy card.
  It's in Approvals." as news and opens Approvals on that card (`ApprovalRouter.select`, so the engine
  refreshes it there). 404, 409 `not_paused` and 503 `hevy_unavailable`: the words with the warning
  symbol, then the list is read again. Hidden when the list is empty or missing (older backend).
- Task rows: "1 of 3 this week" and "From Sunday" in the badge line; `placement_note` under the title in
  muted text, no symbol; `has_block` unchanged.
- The steps row (track kind `metric`): no circle. A walking figure (a plain check once done) in the 44
  point area; a tap says "This one checks itself from your Oura ring." with no request; no swipe to
  finish. A 409 `metric` from the Pi (`APIError.metricTask`) shows the same sentence and is not retried.
- Hevy cards (`hevy_routine_edit`) and coach notes (`coach_note`) in Approvals: label "Hevy" or
  "Coach", the summary, "Why: ...", the notices, then the whole before and after (`CardDetail` reads
  `detail`; `HevyCardWords` draws it), monospaced, scrolling inside the card past 320 points (scaled) or 45 percent of the page, whichever is less,
  lines wrapping, never cut. Removed lines: "−", regular, secondary text, struck through; added: "+",
  semibold, primary text; unchanged: muted. VoiceOver reads "Removed: ..." and "Added: ...". Approve and
  Skip go through `ApprovalEngine`; approve and skip of a Pi card use `APIService.decideCard` (the one
  place), which reads the row back from the answer, and the card settles to the Pi's own sentence. A
  swap card shows its options as buttons (the choice is the approval) and Skip. A note has OK only.
- The reminder review never takes a card (`isReviewable` is texts only); a card can be pinned.
- YouVersion links: already `https` buttons opened with `UIApplication.open` (Safari when the app is
  not there); now with the book glyph.
- Old backend: every new field is optional, so a missing one hides its line, never a decode failure.

**Decisions I made (the brief was silent; each the safer reading).**
- Pinned "Needs your tap" card: a routine change shows its summary and "Open Approvals", never Approve,
  so a Hevy edit is never approved without its whole before and after on screen (the pinned band is
  168 points). A coach note pinned has its OK in place only when the whole note is there (no why, no
  notices, no lines, a summary of 60 characters or less); otherwise "Open Approvals" (review S5).
- The Pi's sentence is shown as it is: done with a tick, failed with the warning symbol, never
  "Failed:" in front. A note's stored "ok" reads "Noted."; a skip reads "Skipped. Nothing was changed in
  Hevy."; expired reads "Nothing was changed. That card expired."; a card approved but not yet applied
  (status approved or claimed after a lost answer) reads "Approved. The Pi is applying it in Hevy." and
  Earlier reads it again for the result.
- A replaced card (backend 40891d8, a second edit in the same turn supersedes the shown card, and its
  Approve or Skip answers 410 with nothing written): `decideCard` turns that 410 into its own error,
  and the card says "This card was replaced by a newer one." with the warning symbol, then Approvals
  reads the list again so the new card shows. The 410 carries the same words as a real expiry ("That
  card expired."), so the app tells them apart by the card's own `expires_at`: before it, the card can
  only have been replaced; after it, it says "Nothing was changed. That card expired." This is kept to
  the Pi cards (the only kind that can be replaced, and the only kind sent through `decideCard`): a Mac
  request's 410 is still its expiry, read back as before. The contract file did not change in 40891d8.
- "Expires" on a card due another day names the day ("Expires Dec 7 at 9:14 PM"), and a card with no
  expiry (the deload return, year 9999) shows none. Mac requests due today read as before.
- The Paused section shows under every day of the strip, like the backlog. "Paused until <day>" uses
  `paused_until`, which the contract calls the day it is back (the brief's wording kept).
- Resume through an approval opens Approvals at once; the message stays on Today for the return.
- 404 on resume reads "Nothing was changed. That pause is not on the Pi any more."; a 409 with no detail
  reads "Nothing was changed. It isn't paused any more."
- The steps sentence is news (no warning symbol), from a tap or from the Pi's 409.
- The pinned task message now carries the accessibility value "Warning" when it is a failure (the
  symbol itself is hidden from VoiceOver); the UI tests read it.
- Fixtures are a new file (`Nova/Debug/FixturesBackend.swift`) hooked into `Fixtures.swift`, so the
  existing fixtures, counts and tests are unchanged unless `-novaFixturesBackend` or `-novaFixturesHevy`
  is passed.

**Review fixes (Dec 1).** From `patches/claude-review-nova-backend-screens-2026-12-01.md` (Claude, read only):
- B1: `MILES_REVIEW` is registered with no actions; a tap on it opens the card in Approvals
  (`PushRouting.route`). A lock screen Approve on an old category push (`MILES_APPROVAL`) reads the
  request first (`PushService.decide`, `PushRouting.lockScreenApprove`): a `hevy_routine_edit` or
  `coach_note`, or a request the read could not get, is opened in Approvals with a note ("Not
  approved yet. Open it in Nova to see the whole card before approving."), never approved. A Mac
  request approves as before, after the read (one extra GET). "The Mac will do it now" is said only
  for a Mac kind (`PushRouting.approvedLine`). Skip from the lock screen is unchanged. The tap
  handling moved from the app delegate to `PushService.handle`, so the fixtures' `-novaPushRoutes
  "button:15:approve"` runs the same path as a real button.
- S1: the listing is capped at `min(320 scaled, 45 percent of the page's scroll view height)`
  (measured with `onGeometryChange`, `Theme.Decision.diffViewportShare`), so at the largest text the
  page beside it can be swiped to Approve and Skip.
- S2: Paused is one row per pause (`PausedGroup`). The backend's group pause lists every member with
  the same `pause_id` (`tasks_view.paused_tasks`), so it shows once as "Workouts" (all members
  `workout` or `cardio`, the backend's only group), a track's name for a track pause, else "3 items",
  with the items named under it ("Run B, Lift day and Easy ride") and one Resume ("Resume Workouts").
  The toast is worded from the answer: a group's has no task, "Resumed your workouts". The header
  count names each item once.
- S3: the overlap is possible: `pauses.start` refuses only a second pause on the same target
  (`find_open` matches kind, id and group), so a task can be under its own pause and its group's (or
  its track's). The rows are keyed by pause (`pause-54`, or `task-41` with no pause id) and each task
  appears once per pause, so the `ForEach` ids are unique; a task under two pauses shows under each,
  with that pause's Resume.
- S4: the swap card's choice goes through `APIService.chooseApproval(..., card: true)` (the `.card`
  rules) from `ApprovalEngine` (`ApprovalAPI.chooseCard`), so its 410 is a replacement before
  `expires_at` and the list is read again.
- S5: see the pinned coach note decision above.
- Nits fixed: N1 (with B1), N2 (`Settled.replaced` is a flag), N3 (a 410 within 2 minutes of expiry
  reads expired), N4 (the resume answer's task is decoded leniently), N6 (the link test fails in words
  when its row never holds still), N7 (an unchanged blank routine line at either end is kept), N8
  (notices at the why line's size).
- Nits left: N4's second half (a 200 with neither `task` nor `change_id` still reads as a decode
  error; the backend always sets `change_id`). N5 (taps in the first second after Home appears are
  lost while Home's first layout holds the main thread): a performance item for a later phase, the
  test sleeps stay. N9 (Today calls `ApprovalRouter.select` then `openApprovals`): `open(approvalID:)`
  would present the push sheet instead of Today's own navigation, a behavior change, so left as is.

**Proof.** (Dec 1, after the review fixes; Xcode 26.4.1, simulator 47AA90F6, one derived data folder,
result bundles deleted after reading.)
- Debug (simulator) and Release (generic simulator, unsigned) builds succeed with no warnings beyond the
  existing "Metadata extraction skipped" note from appintentsmetadataprocessor.
- Release binary scanned with `strings`: 0 hits for `novaFixtures`, `novaPushRoutes`,
  `novaFixturesGroupPause`, `BackendFixtures`, `FixtureUnlock`, `UITestHarness`, `open sesame`,
  `button:`, Skill A, Run B, Lift L1, Lift day, Easy ride, and the short note's text.
- Every check in `Tests/` compiled with `swiftc -swift-version 5 -default-isolation MainActor` and run,
  16 of 16 passed: ApprovalDecode, ApprovalEngine, BarTravel, Greeting, HevyCard, LightBarState,
  MemoryTopics, NightProgress, PushRoute, ScreenCache, TalkCaptions, TalkRules, UnlockTimeline, and
  the three Tasks checks (TasksDayGuard, TasksEditing, TasksBackend) with the multi source command in
  `docs/tasks-day-guard.md`. New: `PushRouteChecks.checkReviewCategory` (B1),
  `TasksBackendChecks.checkPausedGroups` and the group resume in `checkResumeInState` (S2, S3), the
  swap's 410 on the wire (S4), `HevyCardChecks` for the kinds list, the margin, the flag, the
  pinned note and the blank lines.
- New UI tests (`BackendScreensUITests`, 10, all passed alone first): the lock screen Approve on a
  Hevy card, on a coach note and on an unreadable request opens it without a call; on a Mac request it
  still approves; a `MILES_REVIEW` tap opens the card; Approve is reached at AX5 by swiping beside the
  listing, which is under half the page; a group pause is one row with one Resume and the toast
  "Resumed your workouts"; the pinned note with a why opens Approvals; the short note's OK in Chat;
  the replaced swap card.
- Full `NovaUITests` (92 tests, 2 screenshot tests skipped without a folder): run 1, 1 failure,
  `BackendScreensUITests.testSwapCardIsAChoice` ("approval.status.18 never read 'Updated Routine A.':
  missing"; the tap on "Lift L1 tempo" was synthesized after the button held still and nothing
  happened, not even "Sending", so the tap was lost; it then passed 3 of 3 alone, cause not found,
  not changed). Runs 2 and 3, back to back on the final build: 0 failures each (1379 s and 1353 s).
- Screenshots retaken at normal and largest text; the ones the fixes changed are committed:
  `approvals-hevy-edit` (largest: the listing capped, Approve on screen), `approvals-coach-note-and-swap`
  (the notice's size) and the new `today-paused-group`.

**Known limits.**
- `schedule_note`, `schedule`, `category` and `intensity` are decoded nowhere and not shown (not in
  the brief); `upcoming_daily` is still not shown (as before).
- At the largest text sizes the monospaced listing wraps heavily (a set line takes two or three lines);
  nothing is cut and it scrolls, but it is long.
- A Hevy apply that takes longer than the request's 60 seconds is read back like any lost answer.
- The steps row keeps its repeat badge (a metric track's days can be changed like any track's).
- Not run: the real Pi (the backend is still under review fixes), the phone, the YouVersion app's
  universal link (the simulator has no app; Safari opening was checked).
