import Foundation

// A request the Mac is waiting on: a text to a student's chat, or an Evallo edit. Nothing
// happens until it is approved here, one at a time, within two hours of being proposed.
struct Approval: Decodable, Identifiable {
    let id: Int
    let kind: String
    let summary: String
    // The exact words that will be sent, for a text. Nil for an Evallo edit.
    let text: String?
    let chatName: String?
    let status: String
    let expiresAt: String
    // What the Mac said when it finished ("sent ...", or why it failed). Nil until then.
    let result: String?
    let payload: Payload?
    // A Hevy card's or a coach note's whole text (migration 056): the summary, a "Why: ..." line
    // and notices, then each routine's full before and after. Nil on every other kind and from an
    // older backend.
    var detail: String? = nil

    // Only the keys the app shows; the rest of the payload stays on the Pi and Mac.
    struct Payload: Decodable {
        // A reminder is several messages sent in order: the words, then the Zoom link alone.
        let parts: [String]?
        // A session follow up: whose session, when (Eastern ISO), the buttons, and the answer
        // once one was given. Every key is optional and a wrong type reads as missing, so an
        // old request, or a new field the app does not know, never fails the whole list.
        let firstName: String?
        let start: String?
        let end: String?
        let options: [String]?
        let choice: String?
        // A Hevy card or coach note: why the coach suggests it, the notices, and the routines
        // it changes (titles only; the snapshots stay on the Pi)
        let why: String?
        let notices: [String]?
        let routines: [String]?

        private enum Keys: String, CodingKey { case parts, firstName, start, end, options, choice, why, notices, routines }

        init(from decoder: Decoder) throws {
            // A payload that is not an object (an old or odd one) reads as empty
            let c = try? decoder.container(keyedBy: Keys.self)
            parts = try? c?.decode([String].self, forKey: .parts)
            firstName = try? c?.decode(String.self, forKey: .firstName)
            start = try? c?.decode(String.self, forKey: .start)
            end = try? c?.decode(String.self, forKey: .end)
            options = try? c?.decode([String].self, forKey: .options)
            choice = try? c?.decode(String.self, forKey: .choice)
            why = try? c?.decode(String.self, forKey: .why)
            notices = try? c?.decode([String].self, forKey: .notices)
            routines = try? c?.decode([String].self, forKey: .routines)
        }
    }

    // The two kinds the Pi makes and applies itself (piece C). Never claimed by the Mac, never in
    // the reminder review.
    static let hevyKind = "hevy_routine_edit"
    static let coachNoteKind = "coach_note"
    var isHevyEdit: Bool { kind == Self.hevyKind }
    var isCoachNote: Bool { kind == Self.coachNoteKind }
    var isPiCard: Bool { isHevyEdit || isCoachNote }
    // A coach suggestion carries the reason it was made
    var why: String? {
        guard let why = payload?.why?.trimmingCharacters(in: .whitespacesAndNewlines), !why.isEmpty else { return nil }
        return why
    }
    var card: CardDetail { CardDetail(summary: summary, detail: detail, why: why) }

    // What to tell him after he chose `choice`, built from the request the Pi sent BACK, not
    // from what he tapped: a Yes can lose to a Skip or fail to add the task.
    static func confirmation(choice: String, returned: Approval) -> String {
        if choice == "Yes" || returned.kind == "reschedule_offer" {
            switch returned.status {
            case "done": return "Yes. It will be added to your tasks."
            case "skipped": return "Skipped, nothing was added."
            case "failed": return "Could not add the task."
            default: break
            }
        }
        switch choice {
        case "Completed": return "Completed. The Mac will mark it in Evallo."
        case "Canceled": return "Canceled. The Mac will cancel it in Evallo and email the family."
        case "No": return "No. Nothing will be done."
        case "Yes": return "Yes. Recorded, but not added yet."
        default: return "\(choice). Recorded."
        }
    }

    var isText: Bool { kind == "imessage" }
    // "Did the session happen?" for a student, and the yes or no that follows a cancel
    var isStatus: Bool { kind == "evallo_status" }
    var isRescheduleOffer: Bool { kind == "reschedule_offer" }
    var firstName: String? { payload?.firstName }
    var options: [String] { payload?.options ?? [] }
    var choice: String? { payload?.choice }

    // "Saturday 3:30 PM to 4:15 PM", in Eastern time like the push. Nil when the times are missing.
    var sessionWhen: String? {
        guard let start = Self.parse(payload?.start) else { return nil }
        let day = Self.format(start, "EEEE")
        let from = Self.format(start, "h:mm a")
        guard let end = Self.parse(payload?.end) else { return "\(day) \(from)" }
        return "\(day) \(from) to \(Self.format(end, "h:mm a"))"
    }

    private static func parse(_ text: String?) -> Date? {
        guard let text else { return nil }
        let plain = ISO8601DateFormatter()
        if let d = plain.date(from: text) { return d }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    private static func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "America/New_York")
        f.dateFormat = pattern
        return f.string(from: date)
    }
    var isPending: Bool { status == "pending" }

    // The messages in sending order; an older request without parts is one message.
    var messages: [String] {
        if let parts = payload?.parts, !parts.isEmpty { return parts }
        return text.map { [$0] } ?? []
    }

    // The Pi writes UTC with an offset ("2026-11-23T21:00:00+00:00").
    var expiresDate: Date? { ISO8601DateFormatter().date(from: expiresAt) }
}

// A Hevy card's text, read from its `detail` (docs/TASKS_CONTRACT.md, Hevy cards). The head is the
// lines before the first blank line: the summary, an optional "Why: ..." and the notices. After it,
// each routine's full before and after, every line kept: "- " removed, "+ " added, two spaces
// unchanged. Nothing is cut, and nothing is invented: a card with no detail shows its summary.
struct CardDetail: Equatable {
    struct Line: Equatable {
        enum Mark: Equatable {
            case removed, added, same
            // A line without a marker (a wrapped note), or the blank line between two routines
            case plain
        }
        var mark: Mark
        // The words after the two character marker
        var text: String
    }

    var summary: String
    var why: String?
    var notices: [String]
    // Empty when the card has no before and after (a coach note)
    var diff: [Line]

    init(summary: String, detail: String?, why payloadWhy: String? = nil) {
        self.summary = summary
        let text = (detail ?? "").replacingOccurrences(of: "\r\n", with: "\n")
        let lines = text.isEmpty ? [] : text.components(separatedBy: "\n")
        let split = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? lines.count
        var head = Array(lines[..<split])
        // The first line repeats the summary
        if let first = head.first, first.trimmingCharacters(in: .whitespaces) == summary.trimmingCharacters(in: .whitespaces) {
            head.removeFirst()
        }
        var why = payloadWhy
        var notices: [String] = []
        for line in head {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("Why: ") {
                if why == nil { why = String(trimmed.dropFirst(5)) }
            } else if !trimmed.isEmpty {
                notices.append(trimmed)
            }
        }
        self.why = why
        self.notices = notices
        var body = Array(lines[split...])
        // The blank line that ends the head, and any trailing empty lines, are not part of a
        // listing. An unchanged blank routine line ("  ", two spaces) is, and is kept (review N7).
        while let first = body.first, first.isEmpty || first.allSatisfy({ $0 == " " }) && first.count != 2 {
            body.removeFirst()
        }
        while let last = body.last, last.isEmpty || last.allSatisfy({ $0 == " " }) && last.count != 2 {
            body.removeLast()
        }
        diff = body.map { Self.line($0) }
    }

    static func line(_ raw: String) -> Line {
        if raw.hasPrefix("- ") { return Line(mark: .removed, text: String(raw.dropFirst(2))) }
        if raw.hasPrefix("+ ") { return Line(mark: .added, text: String(raw.dropFirst(2))) }
        if raw.hasPrefix("  ") { return Line(mark: .same, text: String(raw.dropFirst(2))) }
        return Line(mark: .plain, text: raw)
    }

    // The symbol a line is drawn with, so removed and added never rely on color
    static func symbol(_ mark: Line.Mark) -> String {
        switch mark {
        case .removed: return "−"
        case .added: return "+"
        case .same, .plain: return " "
        }
    }

    // What VoiceOver reads for a line
    static func spoken(_ line: Line) -> String {
        switch line.mark {
        case .removed: return "Removed: \(line.text)"
        case .added: return "Added: \(line.text)"
        case .same, .plain: return line.text
        }
    }

    // Whether the pinned card (its summary only, two lines) shows the whole note, so OK can be
    // tapped there: no why, no notices, no lines below, and a summary short enough for two lines
    // at the largest size the pinned card draws (review S5). Otherwise it opens Approvals.
    static let pinnedSummaryLimit = 60
    var fitsPinned: Bool {
        why == nil && notices.isEmpty && diff.isEmpty && summary.count <= Self.pinnedSummaryLimit
    }

    var removedCount: Int { diff.filter { $0.mark == .removed }.count }
    var addedCount: Int { diff.filter { $0.mark == .added }.count }
}

struct ApprovalList: Decodable {
    let approvals: [Approval]
}

// A tapped MILES push that reported a problem, shown in full on the error screen.
struct PushNote: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let approvalID: Int?
}

// The Pi's answer to a watchdog decision.
struct WatchdogAnswer: Decodable {
    let status: String
    let message: String
}
