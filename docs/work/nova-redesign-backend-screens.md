# Nova redesign: screens for the pause, schedules and coach backend (Nov 30 2026)

The owner decided on Nov 30 that the app side of the backend phase `feature/pause-schedules-coach`
goes into the redesign (Today), so the backend and the redesign ship together. Built in worktree
`nova-design-d-backend` on branch `design/nova-d-backend`, from `design/nova-d` at 79b7f40.

Source of truth for fields and routes: the backend's `docs/TASKS_CONTRACT.md` and the "Nova" section of
`docs/work/pause-schedules-coach-contract.md`, both in
`~/PersonalProjects/MILES-dev/worktrees/pause-schedules-coach`. Copy the backend's
`TASKS_CONTRACT.md` into this repo's `docs/TASKS_CONTRACT.md` as the first commit, noting the backend
commit it came from. That backend branch is being fixed after review while you build. Build to the
contract as it stands, and keep each new request in one place, so a later change (for example an
approval revision field on Hevy cards) is a one-line edit.

## What to build

1. **Paused section** at the end of Today, from the overview's `paused` list (Task objects with
   `paused_until`). Each row shows its title and "Paused until <day>" (or "Paused" with no end). A
   Resume button calls `POST /pauses/{id}/resume` with an Idempotency-Key and an empty body:
   - `{"task", "change_id"}`: refresh and offer the undo toast;
   - `{"approval_id"}`: the item resumes through an approval, so say so and route to it through the
     existing `ApprovalEngine`;
   - 404 and 409 `not_paused`: a failure in words with the warning symbol, then refresh.
   Hidden when the list is empty.
2. **"k of n this week"** under the title for `per_week` items (`week_count`).
3. **`carried_from`**: a weekly item kept after its day shows "From <weekday>".
4. **`placement_note`** under the title ("Couldn't find a time today."). It isn't a failure, so no
   warning symbol. `has_block` keeps its current badge behavior.
5. **The `metric` steps task**: its title comes from the Pi. It has no circle and no complete or
   reopen; a tap on the circle area says "This one checks itself from your Oura ring." If the Pi
   still answers 409 `metric`, show that sentence.
6. **Hevy cards** (`hevy_routine_edit`) and **coach cards** in Approvals, the reminder review list
   doesn't take them, and the pinned "Needs your tap" card:
   - a summary line, then the full before and after, scrollable and monospaced (the one exception
     to "no monospace", because it is a diff), with removed and added lines marked by symbol and
     weight, never red or green alone;
   - Approve and Skip through `ApprovalEngine`, then the result sentence;
   - a coach card shows a "why" line; a `coach_note` card has OK only.
7. **`youversion` links** open with `UIApplication.open`. Without the app, Safari opens the chapter.
   Same 44 point link buttons as the other links.

## Every piece rules

- Read before writing: the plan (`docs/work/nova-redesign-plan.md`, sections 4, 5, 6, 9 and 11), the
  handoff, `NOVA_DESIGN_SPEC.md`, TodayView, TasksTabState, ApprovalEngine and the piece 4 Approvals
  code.
- Write and edit files with the Write and Edit tools only, never heredocs or shell redirection. If any
  hook blocks a command, stop and report it exactly; do not work around it.
- Do not use Codex or any OpenAI or ChatGPT service. Do not touch the backend repo (only read it),
  `main`, Talk's rules or the bar travel. Do not push. No `Co-Authored-By` trailer.
- No real names, emails or ids. Fixtures use the contract's fakes (Skill A, Run B, Lift L1).
- New decoding must tolerate an old backend: a missing field means the feature is hidden, never a
  decode failure. Add a check in `Tests/` for decoding with and without the new fields.
- Plan section 4: Reduce Motion crossfades only; Dynamic Type to accessibility3 without clipping; 44
  point targets; failures in words with `exclamationmark.triangle`, never red; one cyan.
- Proof: Debug and Release build with no new warnings; Release has no fixture strings; every check
  in `Tests/` compiled and run (the Tasks checks use the multi-source command in
  `docs/tasks-day-guard.md`); UI tests for each item above; all `NovaUITests` pass twice; screenshots
  (normal and largest text) in `docs/design/progress/backend/`; README and handoff updated.
- The disk is small: one derived data folder, and delete result bundles; stop if free space drops
  under 5 GB.
