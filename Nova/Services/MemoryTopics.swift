import Foundation

// The topic chips and the search over Memory's known memories, as pure functions so they can be
// checked without a screen (gap 5.2).
//
// A memory's category can be null, so the chips are built from the categories that are actually
// present. Two spellings of one category ("Tutoring", " tutoring ") are one chip, in the spelling
// first seen. With fewer than two distinct categories there is nothing to choose between, so the
// chip row is hidden. The chips come from the memories loaded so far.
nonisolated enum MemoryTopics {
    // A category as typed, tidied: trimmed, and nil when nothing is left
    static func clean(_ category: String?) -> String? {
        guard let trimmed = category?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return nil }
        return trimmed
    }

    // How two spellings of a category are told to be the same
    static func key(_ category: String) -> String {
        category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    // The distinct categories, in the order each first appears. Empty when fewer than two, which
    // is what hides the chip row.
    static func chips(for memories: [Memory]) -> [String] {
        chips(categories: memories.map(\.category))
    }

    static func chips(categories: [String?]) -> [String] {
        var seen = Set<String>()
        var found: [String] = []
        for category in categories {
            guard let name = clean(category), seen.insert(key(name)).inserted else { continue }
            found.append(name)
        }
        return found.count >= 2 ? found : []
    }

    // The chip that applies: a selected topic that is no longer one of the chips (the row was
    // hidden, or its last memory was removed) falls back to All, so the list is never empty for
    // a reason he cannot see
    static func effective(_ selected: String?, chips: [String]) -> String? {
        guard let selected, chips.contains(where: { key($0) == key(selected) }) else { return nil }
        return selected
    }

    // The known memories for a chip (nil is All) and a search. Both are on the loaded memories.
    static func apply(_ memories: [Memory], topic: String?, query: String) -> [Memory] {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return memories.filter { memory in
            if let topic, clean(memory.category).map(key) != key(topic) { return false }
            if !words.isEmpty, !memory.content.localizedCaseInsensitiveContains(words) { return false }
            return true
        }
    }

    // The caption under a memory: its category only. There is no saved date to show, and a
    // memory with no category has no caption.
    static func caption(for memory: Memory) -> String? {
        clean(memory.category)
    }

    // A category as a chip or caption reads: first letter up, the rest as written
    static func display(_ category: String) -> String {
        guard let first = category.first else { return category }
        return first.uppercased() + category.dropFirst()
    }
}
