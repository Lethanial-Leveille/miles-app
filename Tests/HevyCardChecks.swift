import Foundation

// Standalone checks for the Pi's Hevy cards and coach notes (migration 056): decoding with and
// without `detail`, reading the card's text into its summary, why, notices and before and after,
// and what a card settles to after Approve, Skip, a choice or a refusal. Compiled with
// Nova/Models/Approval.swift, Nova/Services/PushRoute.swift and Nova/Services/ApprovalLogic.swift
// (Foundation only). Made up names only: Lift L1, Routine A, Skill A.

typealias L = ApprovalLogic

private func expect(_ condition: Bool, _ message: String, line: Int = #line) {
    precondition(condition, "line \(line): \(message)")
}

private func decode(_ json: String) -> Approval {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    do { return try decoder.decode(Approval.self, from: Data(json.utf8)) } catch {
        preconditionFailure("decode failed: \(error)")
    }
}

private func card(_ id: Int, kind: String = "hevy_routine_edit", status: String = "pending",
                  result: String? = nil, payload: [String: Any] = [:], detail: String? = nil) -> Approval {
    var object: [String: Any] = ["id": id, "kind": kind, "summary": "Raise Lift L1 in Routine A to 140 pounds",
                                 "text": NSNull(), "chat_name": NSNull(), "status": status,
                                 "expires_at": "2026-12-07T21:00:00+00:00", "payload": payload]
    if let result { object["result"] = result }
    if let detail { object["detail"] = detail }
    let data = try! JSONSerialization.data(withJSONObject: object)
    return decode(String(decoding: data, as: UTF8.self))
}

private let listing = """
Raise Lift L1 in Routine A to 140 pounds
Why: You hit the top of 8 to 10 reps on every set.
Routine B is not in Hevy any more, so it is skipped.

  Routine: Routine A
  1. Lift L1 (Barbell), rest 2 min
-    Set 1: 135 lb x 8 to 10
+    Set 1: 140 lb x 8 to 10
     Set 2: 135 lb x 8 to 10

  Routine: Routine C
+ 2. Lift L2 (Dumbbell)
"""

@main
struct HevyCardChecks {
    static func main() {
        checkDecoding()
        checkCardText()
        checkSettling()
        checkLists()
        print("HevyCardChecks passed")
    }

    static func checkDecoding() {
        // An older backend: no detail, a Mac request reads as before
        let old = decode("""
        {"id":12,"kind":"imessage","summary":"Reminder text to Alex","text":"Hi","chat_name":"Alex",
         "status":"pending","expires_at":"2026-11-30T21:00:00+00:00","result":null,"payload":{"parts":["Hi"]}}
        """)
        expect(old.detail == nil && !old.isPiCard && old.why == nil, "an old request is unchanged")
        expect(old.card.diff.isEmpty && old.card.notices.isEmpty, "no detail, no listing")

        let raise = card(16, payload: ["card": "raise", "why": "Top of the range on every set.",
                                       "routines": ["Routine A"], "notices": ["One notice"]], detail: listing)
        expect(raise.isHevyEdit && raise.isPiCard && !raise.isCoachNote, "kind")
        expect(raise.why == "Top of the range on every set.", "why from the payload")
        expect(raise.payload?.routines == ["Routine A"] && raise.payload?.notices == ["One notice"], "payload")

        // A payload of the wrong shape never fails the list
        let odd = decode("""
        {"id":17,"kind":"coach_note","summary":"s","status":"pending","expires_at":"x",
         "payload":{"why":5,"routines":"Routine A","options":null}}
        """)
        expect(odd.isCoachNote && odd.why == nil && odd.payload?.routines == nil && odd.options.isEmpty, "odd payload")
        // The deload return never expires
        let forever = decode("""
        {"id":19,"kind":"hevy_routine_edit","summary":"s","status":"pending","expires_at":"9999-12-31T00:00:00+00:00"}
        """)
        expect(forever.expiresDate != nil, "year 9999 still reads")
    }

    static func checkCardText() {
        let text = CardDetail(summary: "Raise Lift L1 in Routine A to 140 pounds", detail: listing)
        expect(text.why == "You hit the top of 8 to 10 reps on every set.", "why from the Why line")
        expect(text.notices == ["Routine B is not in Hevy any more, so it is skipped."], "\(text.notices)")
        expect(text.diff.count == 8, "every listing line is kept, with the blank between routines: \(text.diff.count)")
        expect(text.diff[0] == .init(mark: .same, text: "Routine: Routine A"), "unchanged")
        expect(text.diff[2] == .init(mark: .removed, text: "   Set 1: 135 lb x 8 to 10"), "removed")
        expect(text.diff[3] == .init(mark: .added, text: "   Set 1: 140 lb x 8 to 10"), "added")
        expect(text.diff[5] == .init(mark: .plain, text: ""), "the blank between routines")
        expect(text.diff[7] == .init(mark: .added, text: "2. Lift L2 (Dumbbell)"), "last line")
        expect(text.removedCount == 1 && text.addedCount == 2, "counts")

        // The payload's why wins over the line; no detail is just the summary
        let payloadWhy = CardDetail(summary: "s", detail: "s\nWhy: from the line", why: "from the payload")
        expect(payloadWhy.why == "from the payload" && payloadWhy.notices.isEmpty, "payload why")
        let bare = CardDetail(summary: "Put Skill A back", detail: nil)
        expect(bare.why == nil && bare.notices.isEmpty && bare.diff.isEmpty, "bare")
        // A coach note: no blank line, so everything after the summary is its words
        let note = CardDetail(summary: "Your first week back with Skill A: go easier for 7 days.",
                              detail: "Your first week back with Skill A: go easier for 7 days.\nSkill A hold: about 20 seconds.\nYour routines stay exactly as saved; this is a note only.")
        expect(note.diff.isEmpty && note.notices.count == 2, "note lines")

        // Pinned, a note's OK shows only when the whole note is there (review S5)
        expect(!note.fitsPinned, "a note with lines opens Approvals")
        expect(!CardDetail(summary: "Lift L1 stalled.", detail: "Lift L1 stalled.\nWhy: three flat sessions").fitsPinned,
               "a why line opens Approvals")
        expect(CardDetail(summary: "Rest day well taken.", detail: "Rest day well taken.").fitsPinned, "a bare short note")
        expect(!CardDetail(summary: String(repeating: "a", count: 61), detail: nil).fitsPinned, "too long for two lines")

        // An unchanged blank routine line at either end of the listing is kept (N7)
        let edges = CardDetail(summary: "s", detail: "s\n\n  \n+ Set 4\n  \n")
        expect(edges.diff == [.init(mark: .same, text: ""), .init(mark: .added, text: "Set 4"), .init(mark: .same, text: "")],
               "\(edges.diff)")

        // Marked by symbol, never by color alone, and read aloud by what they are
        expect(CardDetail.symbol(.removed) == "−" && CardDetail.symbol(.added) == "+", "symbols")
        expect(CardDetail.spoken(.init(mark: .removed, text: "x")) == "Removed: x", "spoken")
        expect(CardDetail.spoken(.init(mark: .added, text: "x")) == "Added: x", "spoken")
    }

    static func checkSettling() {
        // Approve answers with the result sentence, done or failed
        let applied = card(15, status: "done", result: "Updated Lift L1. Refresh routines in the Hevy app.")
        expect(L.accepted(.approve, returned: applied)
               == .settled(.init(kind: .approved, line: "Updated Lift L1. Refresh routines in the Hevy app.")), "applied")
        let changed = card(15, status: "failed",
                           result: "Your routine changed in Hevy since this was proposed. Nothing was changed. I can propose it again.")
        let failed = L.accepted(.approve, returned: changed)
        expect(failed == .settled(.init(kind: .failed, line: changed.result!)), "the Pi's words, no Failed: prefix")
        expect(L.isWarning(failed.settled!.kind), "a failure gets the warning symbol")
        let partial = card(15, status: "failed", result: "Updated A. Hevy didn't save B as planned. I put it back as it was. Not tried: C.")
        expect(L.accepted(.approve, returned: partial).settled?.line == partial.result, "the per routine report")
        expect(L.accepted(.approve, returned: card(15, status: "done")).settled?.line == L.cardAppliedLine, "no sentence")
        expect(L.accepted(.approve, returned: card(15, status: "claimed")).settled?.line == L.cardApplyingLine,
               "applied later by the Pi's timer")
        expect(L.accepted(.skip, returned: card(15, status: "skipped"))
               == .settled(.init(kind: .skipped, line: "Skipped. Nothing was changed in Hevy.")), "skip")
        // The swap's choice settles the same way
        expect(L.accepted(.choose("Lift L1 paused"), returned: applied).settled?.kind == .approved, "choice")
        // A coach note's OK is stored as "ok", which is not shown as a sentence
        let note = card(17, kind: "coach_note", status: "done", result: "ok")
        expect(L.accepted(.approve, returned: note) == .settled(.init(kind: .approved, line: L.noteDoneLine)), "OK")
        expect(L.accepted(.skip, returned: card(17, kind: "coach_note", status: "skipped")).settled?.line == "Skipped.", "note skip")

        // Refusals are read back: expired (410), already used (409), still pending (422 Choose one.)
        let expired = L.afterFailure(.approve, .refused("Nothing was changed. That card expired."),
                                     read: card(15, status: "expired"))
        expect(expired == .settled(.init(kind: .expired, line: L.cardExpiredLine)) && L.isWarning(expired.settled!.kind), "expired")
        let used = L.afterFailure(.approve, .refused("Nothing was changed. That card was already used."), read: applied)
        expect(used.settled?.line == applied.result, "already used settles to what it did")
        let choose = L.afterFailure(.approve, .refused("Choose one."), read: card(18, payload: ["options": ["A", "B"]]))
        expect(choose == .rejected("Choose one."), "still pending rolls back with the Pi's words")
        expect(L.afterFailure(.approve, .unknown, read: nil) == .unsure, "no read is not sure")

        // 410 on a Hevy card (backend 40891d8): a newer card in the same turn replaced it. Before its
        // own expiry it can only have been replaced; after it, it expired. Nothing was written either
        // way, so it is said with the warning symbol, and the replaced case asks for the list again.
        let now = Date(timeIntervalSince1970: 1_796_000_000)   // Nov 30 2026
        let early = card(15, status: "expired")   // expires 2026-12-07, after now
        let replaced = L.afterFailure(.approve, .gone, read: early, shown: card(15), now: now)
        expect(replaced == .settled(.init(kind: .expired, line: L.cardReplacedLine, replaced: true)), "\(replaced)")
        expect(L.cardReplacedLine == "This card was replaced by a newer one.", "the words")
        expect(L.isWarning(replaced.settled!.kind) && L.isReplaced(replaced), "warning, and a refresh")
        let skipped = L.afterFailure(.skip, .gone, read: early, now: now)
        expect(L.isReplaced(skipped), "a Skip on the old card says the same")
        // The read back failed: the card as shown decides
        expect(L.isReplaced(L.afterFailure(.approve, .gone, read: nil, shown: card(15), now: now)), "no read")
        // Past its own time it simply expired
        let late = Date(timeIntervalSince1970: 1_900_000_000)
        let expiredState = L.afterFailure(.approve, .gone, read: early, now: late)
        expect(expiredState == .settled(.init(kind: .expired, line: L.cardExpiredLine)) && !L.isReplaced(expiredState),
               "expired, not replaced")
        // The phone's clock a minute behind the Pi's: a card that truly expired still reads expired (N3)
        let expiry = early.expiresDate!
        expect(!L.isReplaced(L.afterFailure(.approve, .gone, read: early, now: expiry.addingTimeInterval(-60))),
               "within the margin it expired")
        expect(L.isReplaced(L.afterFailure(.approve, .gone, read: early, now: expiry.addingTimeInterval(-600))),
               "well before its expiry it was replaced")
        // The flag, not the words, asks for the refresh (N2)
        expect(!L.isReplaced(.settled(.init(kind: .expired, line: L.cardReplacedLine))), "words alone do not")
        // A swap card's choice answered 410 reads the same way (S4)
        expect(L.isReplaced(L.afterFailure(.choose("Lift L1 tempo"), .gone, read: card(18, status: "expired"), now: now)),
               "the swap card's 410")
        // A 410 never settles a Mac request this way: only Pi cards are sent through the card route
        expect(!L.isReplaced(L.afterFailure(.approve, .refused("That request expired, so nothing was done."),
                                            read: decode("""
            {"id":12,"kind":"imessage","summary":"s","status":"expired","expires_at":"2026-12-07T21:00:00+00:00"}
            """))), "a Mac request's expiry reads as before")

        // A Mac request is unchanged by any of this
        let mac = decode("""
        {"id":10,"kind":"evallo_edit","summary":"Move a session","status":"done","expires_at":"x","result":"Done in Evallo"}
        """)
        expect(L.accepted(.approve, returned: nil) == .settled(.init(kind: .approved, line: "Approved. Your Mac will do it now.")), "mac")
        expect(L.afterFailure(.approve, .unknown, read: mac).settled?.line == "Done in Evallo", "mac read back")
    }

    static func checkLists() {
        // The reminder review takes texts only, never a card
        expect(!L.isReviewable(card(15)) && !L.isReviewable(card(17, kind: "coach_note")), "not in the review")
        // A card can be pinned like any request
        expect(L.newest([card(15), card(17, kind: "coach_note")], now: Date(timeIntervalSince1970: 0))?.id == 17, "pinned")
        // Earlier says what the Pi did, in the card's words
        expect(L.earlierLine(card(17, kind: "coach_note", status: "done", result: "ok")) == L.noteDoneLine, "earlier note")
        expect(L.earlierLine(card(15, status: "failed", result: "Hevy didn't save it.")) == "Hevy didn't save it.", "earlier")
        expect(L.earlierLine(card(15, status: "pending")) == "Waiting on you", "pending")
        expect(L.needsMacResult(status: "claimed"), "a card being applied is read again")
        // The lock screen's list of Pi card kinds is the model's (review B1)
        expect(PushIDs.piCardKinds == [Approval.hevyKind, Approval.coachNoteKind], "the same kinds")
        expect(PushIDs.piCardKinds.allSatisfy { kind in card(1, kind: kind).isPiCard }, "each is a Pi card")
    }
}
