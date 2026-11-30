# Nova redesign, Today parity: builder brief (Nov 30 2026)

Merge blocker 1 of `docs/work/nova-redesign-plan.md` section 9. Read the plan first, sections 4
(motion, every piece rules), 5, 6, 9 and 11, and `docs/design/NOVA_DESIGN_SPEC.md` for the look.
Nova `main` is at c41099f and already has the task editing this piece copies. Built in worktree
`nova-design-d-today` on branch `design/nova-d-today`, from `design/nova-d` at the piece 5 merge.

## What Today must do, matching main's `TasksTabView` exactly

1. Rename by tapping the title, on its own full-width line (the tap to edit fix, c41099f).
2. Delete.
3. Repeat: the repeat sheet and its badge; the repeat choice in the add task sheet.
4. The five second undo toast.
5. Reading and show links.
6. 44 point targets on the badge and the link buttons.
7. The day guard (`409 day_changed`), the `assignment_changed` notice, Idempotency-Key reuse and every
   other behavior in `docs/tasks-day-guard.md` and `Tests/TasksEditingChecks.swift`: same
   `TasksTabState`, same requests, no new route, no payload change.

The state and requests are shared through `TasksTabState`; only the view is restyled with the
redesign's tokens and components. Do not invent rows or fields.

## Then

- `TasksTabView` is removed once Today does everything it did, and nothing else references it.
- The `TasksTapToEditUITests` move to Today and pass there, plus UI tests for rename, delete, repeat,
  the undo toast and links on Today.
- Fixtures inside `#if DEBUG`, made up names only.

## Every piece rules

- Read before writing. Write and edit files with the Write and Edit tools only, never heredocs or
  shell redirection into source files. If any hook blocks a command, stop and report it exactly; do
  not work around it.
- Do not touch the backend, `main`, Talk's rules or the bar travel. Do not push. No `Co-Authored-By`
  trailer.
- No real names, emails or ids anywhere.
- Plan section 4: Reduce Motion crossfades only; Dynamic Type to accessibility3 without clipping; 44
  point targets; failures in words with `exclamationmark.triangle`, never red; one cyan.
- Proof: Debug and Release build with no new warnings; Release has no fixture strings; every check
  in `Tests/` compiled with `swiftc -swift-version 5 -default-isolation MainActor` and run (the Tasks
  checks use the multi-source command in `docs/tasks-day-guard.md`); all `NovaUITests` pass twice;
  screenshots of Today (normal and largest text) in `docs/design/progress/today/`; README and the
  handoff updated in the same commits.
- The disk is small: delete result bundles and derived data you no longer need; stop and report if
  free space drops under 5 GB.
