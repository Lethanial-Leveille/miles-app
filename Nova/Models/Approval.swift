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

        private enum Keys: String, CodingKey { case parts, firstName, start, end, options, choice }

        init(from decoder: Decoder) throws {
            // A payload that is not an object (an old or odd one) reads as empty
            let c = try? decoder.container(keyedBy: Keys.self)
            parts = try? c?.decode([String].self, forKey: .parts)
            firstName = try? c?.decode(String.self, forKey: .firstName)
            start = try? c?.decode(String.self, forKey: .start)
            end = try? c?.decode(String.self, forKey: .end)
            options = try? c?.decode([String].self, forKey: .options)
            choice = try? c?.decode(String.self, forKey: .choice)
        }
    }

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
