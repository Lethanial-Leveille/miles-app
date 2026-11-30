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

`miles-app` is public. Do not push `design/nova-d` or `design/nova-d-p2` until all of this is done:

1. Replace the personal strings in `docs/design/mockups/` and `docs/design/NOVA_DESIGN_SPEC.md` with
   made up ones, and use "Lethanial" for his name everywhere.
2. Rewrite the branch history so the original strings are gone from every commit, not only the tip.
3. Rescan every commit to be pushed (added lines, messages, file paths, branch names) for names,
   emails, ids, tokens and addresses.

Not tonight; do it when he says.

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
