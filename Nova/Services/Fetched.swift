import Foundation

// One read and everything a section needs to say about it: the value so far, why it could not
// be had, or that a refresh failed over a value it already shows.
struct Fetched<Value> {
    var value: Value?
    // Set only while there is no value to show: the section's failed state, with Try again
    var failure: String?
    // A refresh failed but the value on screen is still the last good one
    var refreshFailed = false

    // Nothing yet, and nothing has gone wrong yet: the shaped placeholder
    var isFirstLoad: Bool { value == nil && failure == nil }

    mutating func succeed(_ value: Value) {
        self.value = value
        failure = nil
        refreshFailed = false
    }

    mutating func fail(_ error: Error) {
        if value == nil {
            failure = error.localizedDescription
        } else {
            refreshFailed = true
        }
    }

    // Try again: back to the placeholder until the next answer
    mutating func restart() {
        if value == nil { failure = nil }
    }
}
