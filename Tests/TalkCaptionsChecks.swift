import Foundation

// Standalone checks for Talk's captions. Compiled with Nova/Services/TalkCaptions.swift alone.
// Widths are counted in characters here (one unit per character), so the numbers are readable.

private func measure(_ s: String) -> Double { Double(s.count) }

private func expect(_ condition: Bool, _ message: String, line: Int = #line) {
    precondition(condition, "line \(line): \(message)")
}

@main
struct TalkCaptionsChecks {
    static func main() {
        typealias C = TalkCaptions

        // Lines never exceed the width, never split a word, and lose no word
        let reply = "Three things left today: Reading, Stretching, and Water the cactus. Reading is skipped for today."
        let lines = C.lines(reply, width: 20, measure: measure)
        expect(lines.allSatisfy { $0.count <= 20 }, "\(lines)")
        expect(lines.joined(separator: " ") == reply, "words lost or changed")

        // A word longer than a line gets a line of its own, never an ellipsis
        let long = C.lines("a supercalifragilisticexpialidocious word", width: 10, measure: measure)
        expect(long == ["a", "supercalifragilisticexpialidocious", "word"], "\(long)")

        // Captions hold at most two lines, start a new caption at a sentence end, and together
        // are the whole reply in order
        let captions = C.captions(reply, width: 20, measure: measure)
        for caption in captions {
            expect(C.lines(caption, width: 20, measure: measure).count <= 2, "over two lines: \(caption)")
            expect(!caption.contains("…") && !caption.contains("..."), "ellipsis: \(caption)")
        }
        expect(captions.joined(separator: " ") == reply, "\(captions)")
        expect(captions.contains { $0.hasSuffix("cactus.") }, "the first sentence ends a caption: \(captions)")
        expect(captions.contains { $0.hasPrefix("Reading is") }, "the second sentence starts one")

        // Sentences keep their marks; a dot inside a number is not an end
        expect(C.sentences("It is 4.15 now. Go! Done?") == ["It is 4.15 now.", "Go!", "Done?"], "\(C.sentences("It is 4.15 now. Go! Done?"))")

        // His live words: only the last lines, whole words, no ellipsis
        let said = "please remind me to call the bank tomorrow morning before nine"
        let tail = C.tail(said, lines: 2, width: 20, measure: measure)
        expect(said.hasSuffix(tail), "not the newest words: \(tail)")
        expect(C.lines(tail, width: 20, measure: measure).count <= 2, "\(tail)")

        // Timing: each caption in turn, in proportion to its length, the last held at the end
        let parts = ["aaaa", "bbbbbbbb", "cccc"]   // 4, 8, 4 characters of 16
        expect(C.index(of: parts, elapsed: 0, total: 16, charactersPerSecond: 1) == 0, "start")
        expect(C.index(of: parts, elapsed: 3.9, total: 16, charactersPerSecond: 1) == 0, "first")
        expect(C.index(of: parts, elapsed: 4.1, total: 16, charactersPerSecond: 1) == 1, "second")
        expect(C.index(of: parts, elapsed: 11.9, total: 16, charactersPerSecond: 1) == 1, "second ends")
        expect(C.index(of: parts, elapsed: 12.1, total: 16, charactersPerSecond: 1) == 2, "third")
        expect(C.index(of: parts, elapsed: 99, total: 16, charactersPerSecond: 1) == 2, "held at the end")
        // The real length rescales the timing: twice as long, twice as late
        expect(C.index(of: parts, elapsed: 7.9, total: 32, charactersPerSecond: 1) == 0, "rescaled")
        // Before the length is known, the speaking rate stands in; running past the estimate
        // holds the last caption rather than wrapping
        expect(C.index(of: parts, elapsed: 5, total: nil, charactersPerSecond: 1) == 1, "estimated")
        expect(C.index(of: parts, elapsed: 40, total: nil, charactersPerSecond: 1) == 2, "past the estimate")
        expect(C.index(of: [], elapsed: 3, total: nil, charactersPerSecond: 1) == 0, "empty")

        print("TalkCaptionsChecks: all passed")
    }
}
