# Tasks day guard handoff

Nova `feature/tasks-day-guard` starts at canonical `d9e8c9f`. The paired
backend implementation is `a9d2fda` on `feature/tasks-followups`, implementing
the owner approved contract at `9e1fd59`. The [Tasks contract](TASKS_CONTRACT.md)
matches the paired backend copy.

Complete and reopen carry the day from the overview snapshot that rendered
the selected row. The action captures its task ID, day and kind before the
asynchronous call, so a refresh cannot change a queued action. On
`409 day_changed`, the app shows the notice and reloads without retrying the
write. A failed reload preserves the notice and displays the refresh error.
The task remains busy until the action and its reload finish.

## Compatibility and release order

| App | Backend | Result |
|---|---|---|
| Updated | Updated `a9d2fda` | The guard rejects an outdated rendered day. Nova shows the notice and refreshes. |
| Legacy `d9e8c9f` | Updated | Bodyless actions still work on the backend's current task day. They carry no stale day protection. |
| Updated | Legacy `51676b9` | The routes ignore the supplied day and can mutate the new day's occurrence. The response still decodes in the app. This pairing is unsafe for guarded use. |
| Legacy | Legacy | Existing behavior, including the stale row limitation. |

After separate rollout approval, ship and verify the guarded backend first.
Then ship the paired Nova build. If the backend guard must be rolled back,
pause Tasks writes or revert the paired app before proceeding and confirm
that the owner understands the return to legacy behavior. Keep the backup
phase and production rollout gates unchanged.

## Verification

The standalone check uses the actual Nova task model, view state and API
service. It substitutes a synthetic host and login and uses an in process
URL protocol. The checks passed and cover both wire actions, typed conflict handling,
authentication, visible notice and refresh failures, stale rows across
midnight and 04:00, overlapping refreshes and repeated taps.

```sh
out=$(mktemp -d)
swiftc -swift-version 5 -default-isolation MainActor -module-cache-path "$out/cache" \
  Nova/Models/*.swift Nova/Utilities/ServerDate.swift Nova/Services/APIService.swift Nova/Services/ChatService.swift \
  Nova/Views/TasksTabState.swift Tests/TasksDayGuardChecks.swift -o "$out/checks"
"$out/checks"
```

The editing checks (piece 3: new Task fields, request bodies, Idempotency-Key
reuse, the undo toast, `assignment_changed` and link rules) build the same
sources with `Tests/TasksEditingChecks.swift` in place of the day guard file.
The pause, schedules and coach checks (the new Task fields with and without
the new keys, the resume route on the wire and in the tasks state, the steps
row's 409 `metric`, YouVersion links) build them with
`Tests/TasksBackendChecks.swift`.

The four request combinations for each backend revision also passed
with in process FastAPI clients and throwaway databases. The tests rendered
an overview at midnight, submitted complete or reopen just after 04:00
with the old day or no body, and checked exact completion rows.

The unsigned generic iOS build passed with Xcode 26.4.1 using the Nova
scheme. The build required local access to Xcode's asset and compiler
services.

```sh
xcodebuild -project Nova.xcodeproj -scheme Nova -destination 'generic/platform=iOS' \
  -derivedDataPath "$(mktemp -d)" CODE_SIGNING_ALLOWED=NO \
  COMPILER_INDEX_STORE_ENABLE=NO build
```

Physical device interaction and rollout remain
outside this local checkpoint. Migration 046 and voice changes remain separate.
