import Foundation

// Standalone: compile with Nova/Models/Approval.swift. Fakes only.
@main
struct ApprovalDecodeChecks {
    static func main() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        func approval(_ json: String) throws -> Approval {
            try decoder.decode(Approval.self, from: Data(json.utf8))
        }
        let status = try approval("""
        {"id":5,"kind":"evallo_status","summary":"s","text":null,"chat_name":null,"status":"pending",
         "expires_at":"2026-11-28T21:00:00+00:00","result":null,
         "payload":{"session_id":"0123456789abcdef01234567","first_name":"Alex",
                    "start":"2026-11-28T15:30:00-05:00","end":"2026-11-28T16:15:00-05:00",
                    "options":["Completed","Canceled"]}}
        """)
        precondition(status.isStatus && status.firstName == "Alex" && status.choice == nil)
        precondition(status.options == ["Completed", "Canceled"])
        precondition(status.sessionWhen == "Saturday 3:30 PM to 4:15 PM")
        let done = try approval("""
        {"id":6,"kind":"evallo_status","summary":"s","status":"approved","expires_at":"x",
         "payload":{"first_name":"Alex","options":["Completed","Canceled"],"choice":"Completed"}}
        """)
        precondition(done.choice == "Completed" && done.sessionWhen == nil)
        let offer = try approval("""
        {"id":7,"kind":"reschedule_offer","summary":"s","status":"pending","expires_at":"x",
         "payload":{"first_name":"Jordan","options":["Yes","No"]}}
        """)
        precondition(offer.isRescheduleOffer && offer.options == ["Yes", "No"])
        // An old text approval, and a payload with wrong types, still decode
        let old = try approval("""
        {"id":1,"kind":"imessage","summary":"s","text":"hi","chat_name":"Alex","status":"pending",
         "expires_at":"x","payload":{"parts":["hi","link"]}}
        """)
        precondition(old.isText && old.messages == ["hi", "link"] && old.options.isEmpty && old.firstName == nil)
        let odd = try approval("""
        {"id":2,"kind":"evallo_status","summary":"s","status":"pending","expires_at":"x",
         "payload":{"options":"nope","first_name":5,"choice":null}}
        """)
        precondition(odd.options.isEmpty && odd.firstName == nil)
        let bare = try approval("""
        {"id":3,"kind":"imessage","summary":"s","status":"pending","expires_at":"x"}
        """)
        precondition(bare.payload == nil)
        // A payload that is a string or an array reads as empty, never throws
        let str = try approval("""
        {"id":8,"kind":"evallo_status","summary":"s","status":"pending","expires_at":"x","payload":"old"}
        """)
        precondition(str.payload != nil && str.options.isEmpty && str.sessionWhen == nil)
        let arr = try approval("""
        {"id":9,"kind":"imessage","summary":"s","status":"pending","expires_at":"x","payload":[1,2]}
        """)
        precondition(arr.payload != nil && arr.messages.isEmpty && arr.firstName == nil)
        // Times with fractional seconds parse too
        let frac = try approval("""
        {"id":10,"kind":"evallo_status","summary":"s","status":"pending","expires_at":"x",
         "payload":{"start":"2026-11-28T15:30:00.000-05:00","end":"2026-11-28T16:15:00.250-05:00","options":["Completed","Canceled"]}}
        """)
        precondition(frac.sessionWhen == "Saturday 3:30 PM to 4:15 PM")
        // The confirmation is worded from the status the Pi returned, not from the tap
        func offerBack(_ status: String) throws -> Approval {
            try approval("""
            {"id":11,"kind":"reschedule_offer","summary":"s","status":"\(status)","expires_at":"x",
             "payload":{"first_name":"Jordan","options":["Yes","No"]}}
            """)
        }
        let offerDone = try offerBack("done"), offerSkipped = try offerBack("skipped")
        let offerFailed = try offerBack("failed"), offerPending = try offerBack("pending")
        precondition(Approval.confirmation(choice: "Yes", returned: offerDone)
                     == "Yes. It will be added to your tasks.")
        precondition(Approval.confirmation(choice: "Yes", returned: offerSkipped)
                     == "Skipped, nothing was added.")
        precondition(Approval.confirmation(choice: "Yes", returned: offerFailed)
                     == "Could not add the task.")
        precondition(!Approval.confirmation(choice: "Yes", returned: offerPending).contains("added to your tasks"))
        precondition(Approval.confirmation(choice: "No", returned: offerSkipped)
                     == "Skipped, nothing was added.")
        precondition(Approval.confirmation(choice: "Completed", returned: done)
                     == "Completed. The Mac will mark it in Evallo.")
        print("ApprovalDecodeChecks passed")
    }
}
