# Nova redesign: backend gaps

What the direction D screens want and the app cannot do today. The app hides each one. This is the
backlog for the backend lane; nothing here is built in the app branch.

- Menu, Chats and New chat: multiple chat threads; no thread model or `/chats` routes exist (Menu shows History by day instead).
- Memory topic chips: a non null `category` on every memory; `category` is often null in `GET /memories`.
- Memory row caption "saved in October": a creation date; `GET /memories` has no `created_at`.
- Today week strip, past days: a calendar read for a given past day; `GET /calendar/events` starts at the start of today.
- Today "Add a task or event": a create event route; only `PATCH` and `DELETE /calendar/events/{id}` exist.
- Approvals, Earlier: recently decided requests with their result line; `GET /approvals` returns pending only.
- Reminder review, edit a draft: a route to change an approval's text or parts before approving; none exists.
- Reminder review caption "3 people": the chat's member count; not in the approval payload.
- Nightly review "Tomorrow's must dos" and Confirm plan: a structured plan for tomorrow and a confirm route; the session has only messages and a close.
- Settings, Voice "Victoria": a voice choice route; none exists.
- Settings, Location "city for weather, exact for distance": location sharing beyond the Home presence report; only `POST /presence` exists.
- Settings, Calendar "3 calendars": a list of connected calendars; only `unreadable` names come back with events.
- Settings, Tutoring "Evallo and Messages on your Mac": a status of the Mac's Evallo and Messages links; none exposed to the app.
- Settings, Health "Oura, Hevy": Oura and Hevy connections; only Apple Health sync exists.
- Settings, Pi status "backed up last night": last backup time; `GET /status/details` has no backup field.
- Unlock "Connected to your Pi" before Face ID: an unauthenticated reachability check; `/status` needs a login.
- "Needs your tap" card tied to a chat message: a link from a Nova reply to the approval it created; approvals carry no message id.
- Talk, tap in Thinking to cancel: a route that stops a turn already on the Pi before its tools run; none exists, so the app can only stop waiting for it.
- Talk, note when an earlier turn finishes: a list of the tools a turn ran and what each changed (for example "added 1 task") in the stream done event; today it carries only progress lines, the reply and a receipt.
