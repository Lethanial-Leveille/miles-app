import Foundation

// Captions for Talk: her reply cut into subtitles of at most two lines, each shown while that
// part of her voice plays, and his live words shown as their last few lines. Pure (Foundation
// only, the width of a word comes in as a function), so Tests/TalkCaptionsChecks.swift checks it.
//
// Nothing is ever cut with an ellipsis: lines break between words, and a word too long for a
// line gets a line of its own (the view lets it wrap).
enum TalkCaptions {

    // Greedy word wrap into lines no wider than `width`
    static func lines(_ text: String, width: Double, measure: (String) -> Double) -> [String] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var lines: [String] = []
        var current = ""
        for word in words {
            let candidate = current.isEmpty ? word : current + " " + word
            if current.isEmpty || measure(candidate) <= width {
                current = candidate
            } else {
                lines.append(current)
                current = word
            }
        }
        if !current.isEmpty { lines.append(current) }
        return lines
    }

    // Subtitles of at most `perCaption` lines, in order. A sentence end inside a caption starts
    // the next caption, so a caption never runs one sentence into the start of the next when
    // the break can fall there.
    static func captions(_ text: String, width: Double, perCaption: Int = 2,
                         measure: (String) -> Double) -> [String] {
        var captions: [String] = []
        for sentence in sentences(text) {
            let sentenceLines = lines(sentence, width: width, measure: measure)
            var index = 0
            while index < sentenceLines.count {
                let end = min(index + perCaption, sentenceLines.count)
                captions.append(sentenceLines[index..<end].joined(separator: " "))
                index = end
            }
        }
        return captions
    }

    // The last `count` lines of his words as he says them, so the newest stay in view with no
    // ellipsis
    static func tail(_ text: String, lines count: Int, width: Double, measure: (String) -> Double) -> String {
        let all = lines(text, width: width, measure: measure)
        return all.suffix(count).joined(separator: " ")
    }

    // Which caption plays `elapsed` seconds into her voice. Each caption gets time in proportion
    // to its length. `total` is the voice's length once known; until then it is estimated from
    // the speaking rate, and never taken as shorter than what has already played.
    static func index(of captions: [String], elapsed: Double, total: Double?,
                      charactersPerSecond: Double) -> Int {
        guard !captions.isEmpty else { return 0 }
        let lengths = captions.map { Double(max($0.count, 1)) }
        let characters = lengths.reduce(0, +)
        let length = max(total ?? characters / charactersPerSecond, elapsed, 0.001)
        var start = 0.0
        for (i, chars) in lengths.enumerated() {
            start += length * chars / characters
            if elapsed < start { return i }
        }
        return captions.count - 1
    }

    // Splits after . ! or ? followed by a space, keeping the mark with its sentence
    static func sentences(_ text: String) -> [String] {
        var result: [String] = []
        var current = ""
        let characters = Array(text)
        for (i, character) in characters.enumerated() {
            current.append(character)
            let ends = character == "." || character == "!" || character == "?"
            let next = i + 1 < characters.count ? characters[i + 1] : " "
            if ends && next.isWhitespace {
                let sentence = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !sentence.isEmpty { result.append(sentence) }
                current = ""
            }
        }
        let rest = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rest.isEmpty { result.append(rest) }
        return result
    }
}
