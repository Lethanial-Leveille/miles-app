# Nova redesign, piece 4: builder brief (Nov 30 2026)

Piece 4 of `docs/work/nova-redesign-plan.md`. Read that plan first: sections 2 (screen map), 4
(motion, every piece rules), 5 (gaps: hidden, never invented), 6 (decisions), 7 (contract answers;
7.1, 7.2, 7.5 and 7.8 bind this piece), 9 and 10. Source of truth for the look:
`docs/design/NOVA_DESIGN_SPEC.md` and the mockups in `docs/design/mockups/` named below. Visual and
navigation only: no backend, no new route, no change to payloads.

Built in two halves, one builder at a time, each in worktree `nova-design-d-p4` on branch
`design/nova-d-p4` (from `design/nova-d` after piece 3 merged). Each half stops for a Claude review.

## 4a. Approvals, one engine

1. **One approve and skip engine** (`ApprovalEngine`, an `ObservableObject` owned by `HomeShell`
   and passed down). Every place that decides an approval goes through it: Approvals, Reminder
   review, the pinned card in Talk and in Chat, and the push sheet.
   - Approve, skip and choose call the existing `APIService` routes.
   - Rejected (the Pi answered 4xx): roll back, show the Pi's message in words with the warning
     symbol.
   - Unknown (timeout, lost connection): the card locks as "Checking", reads
     `GET /approvals/{id}`, and settles to what the Pi has. If that read fails too: "Not sure this
     went through. Pull to check." and no resend button.
   - An id that is unresolved is locked app wide (one set in the engine): no second send from any
     screen.
   - Requests decided in this launch are kept for Approvals, Earlier (gap 5.4), each refreshed
     through `GET /approvals/{id}` for the Mac's result line. Empty after relaunch.
   - The decision logic (outcome to card state, the lock set, Send all's summary) is a pure type
     with a check executable in `Tests/` (`ApprovalEngineChecks.swift`), in the same pattern as
     `TalkRulesChecks.swift`.
2. **Approvals2** (`Approvals2.dc.html`): `ApprovalsView` restyled; pending list, Earlier, follow up
   questions answered with their own options. Push routing to an approval keeps working.
3. **Batch2, Reminder review** (`Batch2.dc.html`): new `ReminderReviewView`, no new route, built on
   pending `imessage` approvals. Decision 6.1 and contract 7.2 exactly: read only drafts, Skip on
   each, one "Send all N" that sends only the drafts shown and not skipped at that moment, one at
   a time in list order; a failure or expiry does not stop the rest; each draft shows its result;
   the button becomes the summary ("2 sent, 1 expired"); success haptic only if all were sent.
   Caption: chat name and time (no member count). "Expires in" uses the soonest real `expires_at`.
   Never for Evallo changes. Reached from Approvals (and Menu if the mockup shows it there).
4. **"Needs your tap" pinned card** (gap 5.9): the newest pending approval, pinned above the hint
   in Talk (the space `Theme.Talk.pinnedReserve` holds for it) and above the message bar in Chat.
   Same engine. A follow up question there opens Approvals instead of answering inline. It fades in
   and out in place; nothing slides. In Talk it must not overlap the words area or the bar: the
   existing UI test "the bar never crosses text" must keep passing, and the card's text joins that
   check. Tapping the card's buttons must not count as a Talk tap.
5. **Fixtures**: approvals (one plain, one follow up question, three `imessage` reminder drafts with
   made up names Alex, Jordan, Sam), with fixture outcomes for approve, a 4xx rejection, and a
   timeout, all inside `#if DEBUG`.
6. **UI tests** in `NovaUITests`: approve from the pinned card in Talk and in Chat; a rejection
   rolls back with words; a timeout shows Checking then settles; Send all with one skipped sends
   the rest and shows the summary; a locked id cannot be sent twice from two screens.

## 4b. Memory, nightly review, Settings, the screens with no mockup

1. **Memory2** (`Memory2.dc.html`): `MemoriesView` restyled. Pending, duplicates and the editor all
   stay. Topic chips built from the categories present; fewer than two distinct, the chip row is
   hidden. The caption shows the category only (no saved date). The chip filter is pure, with a
   check.
2. **Night2** (`Night2.dc.html`): `SessionView` restyled for `nightly_review`. The "Tomorrow's must
   dos" card and Confirm plan are hidden (gap 5.6); Close maps to the existing close and summarize.
   **Live progress bar** per contract 7.8: done over all of today's task rows from
   `GET /tasks/overview` (the rows Today shows); zero tasks hides the bar and says "No tasks today";
   a failed fetch says "Could not load today's tasks". Recomputed on every load, after any task is
   finished or unfinished, and when the Pi's day changes. Unticking a task lowers the count at once.
   This is the app half of his "Today 1/x stays stale" report: the bar is the live number. The
   session's opening line is saved by the Pi and can still be stale; that is the backend phase,
   not this piece. The progress math is pure, with a check.
3. **Settings2** (`Settings2.dc.html`): every existing row kept, regrouped into the mockup's four
   groups, including "Talk captions" and "Talk opens first". Mockup rows with nothing behind them
   are hidden (gap 5.7). No bedtime fields yet (a later backend phase).
4. **No mockup, restyled with the same tokens and components**: `HistoryView`, `DayLogView`,
   `ListsView` (and its detail), `RemindersView`, `CalendarView`, `SystemView`,
   `MemoryDetailView`, `MemoryEditor`, `ErrorDetailView`, `SessionsListView`. Same data, same
   actions; only the look changes. Each section keeps the four states of contract 7.5.
5. **Fixtures** for memories (two or more categories, one pending, one duplicate pair) and a nightly
   review session with today's tasks (some done), made up names only.

## Every half

- Read before writing. Write and edit files with the Write and Edit tools, never heredocs or shell
  redirection into source files. If any hook blocks a command, stop and report exactly what was
  blocked; do not work around it.
- Do not touch Talk's rules, the bar travel, `TasksTabView`, `TodayView`'s task editing (that is
  the Today parity piece), the backend, or `main`. Do not push. No `Co-Authored-By` trailer in
  commits.
- Real names, emails or ids never appear in code, fixtures, tests, docs or commit messages.
- Plan section 4 rules: Reduce Motion gives crossfades only and no loops; Dynamic Type up to
  accessibility3 without clipping; every touch target at least 44 points; failures in words with
  `exclamationmark.triangle`, never red; one cyan.
- Proof before stopping: Debug and Release build with no new warnings; Release has no fixture
  strings; every check in `Tests/` compiled with
  `swiftc -swift-version 5 -default-isolation MainActor` and run; all `NovaUITests` pass (including
  the existing 24); screenshots of every touched screen (normal and largest text) in
  `docs/design/progress/piece4/`; README and the handoff updated in the same commits.
