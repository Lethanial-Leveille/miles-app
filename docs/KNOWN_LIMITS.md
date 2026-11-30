# Known limits

Open findings that are not Blockers. Each was reviewed and deliberately left. Remove an entry when it is fixed.

- **Note** `files/Nova/Services/PushService.swift:49` The lock screen and in-app button title is 'Canceled, emails family', but the contract says 'Canceled, emails the family'. (found by the review loop at 7aa59fc)

- **Note** `files/Nova/Services/PushRoute.swift:205` PushHold.wantsList is set on .sessionList but never read in the app. PushRouter sets SessionRouter.wantsList on its own and never calls listShown, so the field is dead state that only the tests exercise. (found by the review loop at 7aa59fc)

- **Note** `files/Nova/Models/Approval.swift:34` Payload.init calls decoder.container(keyedBy:) without try?, so a payload that is a JSON string or array throws and fails the whole approvals list. That contradicts the comment that a wrong type never fails the list. (found by the review loop at 7aa59fc)

- **Note** `files/Nova/Models/Approval.swift:63` sessionWhen uses a default ISO8601DateFormatter, which rejects fractional seconds or a 'Z' with milliseconds. The day and time then disappear without any error. (found by the review loop at 7aa59fc)

- **Note** `files/Nova/Services/PushRoute.swift:214` A status button tapped on a push that carries no approval_id routes to .none and does nothing at all: no local confirmation and no app open. (found by the review loop at 7aa59fc)

- **Note** `files/Tests/PushRouteChecks.swift:1` The contract requires an xcrun simctl push run for the background tap and the cold launch, and a check that the app builds for the simulator. The diff contains neither and no record that they were run. (found by the review loop at 7aa59fc)

- **Should fix** `files/Nova/Views/ApprovalsView.swift:241` Skip on an evallo_status or reschedule_offer request goes through the generic POST /approvals/{id}/skip route, and the contract says the generic decide route refuses evallo_status. (found by the review loop at 7aa59fc)

- **Should fix** `files/Nova/Services/PushRouter.swift:18` The sheet binding's setter clears whatever is presented whenever SwiftUI writes nil. A dismissal write that arrives late, during an item swap or after a swipe animation, can wipe a newer presentation that was just consumed. (found by the review loop at 7aa59fc)

- **Should fix** `files/Nova/Views/ApprovalsView.swift:241` Skip on a reschedule_offer card now goes through /choose with "Skip", which is not one of the offer's options [Yes, No], so a Skip that used to work through /skip is now refused. (found by the review loop at 7aa59fc)

- **Should fix** `files/Nova/Services/PushRoute.swift:110` STATUS_SKIP on the lock screen now maps to .choose("Skip"), which the contract's /choose refuses, and the test was rewritten to expect that route, so the checks pass while the action fails against the real backend. (found by the review loop at 7aa59fc)

- **Fixed on `fix/tasks-tap-to-edit`** `Nova/Views/TasksTabView.swift`, `Nova/Components/TaskLinkButton.swift` A tap meant for a row's repeat badge (or link button) opened the title action instead, which on a track row showed its track note (found on his phone Nov 29 2026; first reported as taps on titles landing on "Proverbs"). Cause: small hit targets in the row's badge line (the badge was about 12pt tall, right under the title's tap area). The badge and link buttons are now 44pt tall with room around them, and the title's tap target is its own line, full row width. Not a wrong-row bug: the simulator never sent a tap to another row. The redesign branch (`design/nova-d`) should rebase onto this fix rather than fix it again. UI tests: `NovaUITests` (debug only fake, see `UITestHarness.swift`). On the redesign branch the Tasks tab is gone: Today's rows (`Nova/Views/TodayView.swift`, `TaskLine`) keep the same 44pt badge and link buttons and the full width title line, and the same UI tests now drive Today (Today parity piece, Nov 30 2026).
