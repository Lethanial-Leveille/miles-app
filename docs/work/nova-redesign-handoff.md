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
