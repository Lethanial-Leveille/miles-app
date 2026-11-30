import Foundation

// Standalone checks for Memory's topic chips and search (gap 5.2). Compiled with
// Nova/Models/Memory.swift, Nova/Utilities/ServerDate.swift and Nova/Services/MemoryTopics.swift.
// Made up memories only.

private func expect(_ condition: Bool, _ message: String, line: Int = #line) {
    precondition(condition, "line \(line): \(message)")
}

private func memory(_ id: Int, _ content: String, _ category: String?) -> Memory {
    var object: [String: Any] = ["id": id, "content": content, "source": "chat", "confidence": "high"]
    if let category { object["category"] = category }
    let data = try! JSONSerialization.data(withJSONObject: object)
    return try! JSONDecoder().decode(Memory.self, from: data)
}

@main
struct MemoryTopicsChecks {
    static func main() {
        typealias T = MemoryTopics

        let all = [memory(1, "Alex prefers evening sessions", "tutoring"),
                   memory(2, "Lifts on Monday and Saturday", "health"),
                   memory(3, "Jordan studies chemistry", "Tutoring"),
                   memory(4, "Likes oat milk", nil),
                   memory(5, "Sam moves up a unit soon", " tutoring "),
                   memory(6, "Sleeps late on Sundays", "")]

        // Chips are the categories present, one each however they were spelled, in first seen
        // order, in the first spelling; blank and missing categories make none
        expect(T.chips(for: all) == ["tutoring", "health"], "\(T.chips(for: all))")

        // Fewer than two distinct categories: no chips, so the row is hidden
        expect(T.chips(for: []).isEmpty, "none at all")
        expect(T.chips(for: [memory(1, "a", nil), memory(2, "b", "")]).isEmpty, "no categories")
        expect(T.chips(for: [memory(1, "a", "tutoring"), memory(2, "b", "Tutoring"),
                             memory(3, "c", nil)]).isEmpty, "one distinct category")
        expect(T.chips(for: [memory(1, "a", "tutoring"), memory(2, "b", "health")]).count == 2, "two")

        // All is every memory; a chip is that category only, whatever its spelling; a memory with
        // no category is in All and under no chip
        expect(T.apply(all, topic: nil, query: "").map(\.id) == [1, 2, 3, 4, 5, 6], "all")
        expect(T.apply(all, topic: "tutoring", query: "").map(\.id) == [1, 3, 5], "tutoring")
        expect(T.apply(all, topic: "Health", query: "").map(\.id) == [2], "health")
        expect(T.apply(all, topic: "school", query: "").isEmpty, "a topic nobody has")

        // Search narrows within the chip, ignoring case and surrounding spaces
        expect(T.apply(all, topic: nil, query: "  OAT ").map(\.id) == [4], "search")
        expect(T.apply(all, topic: "tutoring", query: "chemistry").map(\.id) == [3], "chip and search")
        expect(T.apply(all, topic: "health", query: "chemistry").isEmpty, "chip excludes the match")

        // A selection that is no longer a chip falls back to All
        let chips = T.chips(for: all)
        expect(T.effective("Tutoring", chips: chips) == "Tutoring", "kept")
        expect(T.effective("school", chips: chips) == nil, "gone")
        expect(T.effective("tutoring", chips: []) == nil, "row hidden")
        expect(T.effective(nil, chips: chips) == nil, "all")

        // The caption is the category only
        expect(T.caption(for: all[0]) == "tutoring", "caption")
        expect(T.caption(for: all[3]) == nil, "no category, no caption")
        expect(T.caption(for: all[5]) == nil, "blank category, no caption")
        expect(T.display("tutoring") == "Tutoring" && T.display("") == "", "display")

        print("MemoryTopicsChecks passed")
    }
}
