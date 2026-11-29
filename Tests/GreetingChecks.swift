import Foundation

// Standalone checks for the Talk greeting. Compiled with Nova/Utilities/Greeting.swift alone.

@main
struct GreetingChecks {
    static func main() {
        // Every hour of the day has exactly one salutation, with the boundaries where the
        // spec puts them
        for hour in 0..<24 {
            let expected: String
            switch hour {
            case 5...11:  expected = "Good morning"
            case 12...16: expected = "Good afternoon"
            default:      expected = "Good evening"
            }
            precondition(Greeting.salutation(hour: hour) == expected, "hour \(hour)")
            precondition(Greeting.line(hour: hour) == "\(expected), Lethanial", "line \(hour)")
        }
        precondition(Greeting.line(hour: 4) == "Good evening, Lethanial")
        precondition(Greeting.line(hour: 5) == "Good morning, Lethanial")
        precondition(Greeting.line(hour: 11) == "Good morning, Lethanial")
        precondition(Greeting.line(hour: 12) == "Good afternoon, Lethanial")
        precondition(Greeting.line(hour: 16) == "Good afternoon, Lethanial")
        precondition(Greeting.line(hour: 17) == "Good evening, Lethanial")
        precondition(Greeting.line(hour: 23) == "Good evening, Lethanial")

        // From a date, in a calendar of its own, so the phone's zone cannot change the answer
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let nineAM = Date(timeIntervalSince1970: 20_000 * 86_400 + 9 * 3_600)
        precondition(Greeting.line(at: nineAM, calendar: calendar) == "Good morning, Lethanial")
        let sevenPM = nineAM.addingTimeInterval(10 * 3_600)
        precondition(Greeting.line(at: sevenPM, calendar: calendar) == "Good evening, Lethanial")

        // Never a nickname
        precondition(Greeting.name == "Lethanial")
        print("GreetingChecks passed")
    }
}
