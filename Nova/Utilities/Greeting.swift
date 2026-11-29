import Foundation

// The line on Talk, by the hour of the phone's day. Foundation only, so
// Tests/GreetingChecks.swift can compile it alone.
nonisolated enum Greeting {
    // Nova always calls him this, never a nickname
    static let name = "Lethanial"

    // 5 up to noon is morning, noon up to 5 in the evening is afternoon, everything else (the
    // evening and the small hours) is evening
    static func salutation(hour: Int) -> String {
        switch hour {
        case 5..<12:  return "Good morning"
        case 12..<17: return "Good afternoon"
        default:      return "Good evening"
        }
    }

    static func line(hour: Int) -> String {
        "\(salutation(hour: hour)), \(name)"
    }

    static func line(at date: Date = Date(), calendar: Calendar = .current) -> String {
        line(hour: calendar.component(.hour, from: date))
    }
}
