import Foundation
import Combine

// Chat runs over REST. A turn streams from POST /chat/stream and falls back to the blocking
// POST /chat when that never starts. The server's /ws socket is not used: it runs the same
// turn with no streaming, and its handler has never worked (asyncio.run inside a live loop).
@MainActor
final class ChatService: ObservableObject {

    enum Connection {
        case checking, online, offline
    }

    @Published var messages:     [ChatMessage] = []
    @Published var connection:   Connection = .checking
    @Published var isTyping:     Bool = false
    // True for the whole turn. isTyping goes false once words arrive, but the reply is still
    // coming, and a second send in that window would start a turn on top of this one.
    @Published private(set) var isResponding = false
    // What Nova is doing while a tool runs, shown in place of THINKING
    @Published private(set) var stage: String? = nil
    @Published var errorMessage: String? = nil
    // When the current turn began, so the typing indicator can show how long it has been waiting
    @Published private(set) var turnStartedAt: Date? = nil
    // Bumped once per reply, a clean trigger for the haptic that history loading will never fire
    @Published private(set) var replyCount = 0
    // Words Talk could not send for him (he left mid sentence, or the mic stopped), waiting to
    // go into Chat's message box unsent. ChatView takes them and clears this.
    @Published var pendingDraft: String?

    func offerDraft(_ words: String) {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        pendingDraft = [pendingDraft, words].compactMap { $0 }.joined(separator: "\n")
    }

    // Whether the last finished turn also made an approval request, for Talk's note about a
    // turn it stopped waiting for
    private(set) var lastTurnMadeRequest = false

    // Nova reads the last 20 messages from every device on each turn, so show her that much
    private let recentContextCount = 20
    // .task restarts every time the Chat tab reappears; this keeps the context from being added twice
    private var hasLoadedRecent = false
    private let conversationID = UUID()
    private var proposalReceipts: [APIService.Channel: String] = [:]
    static let droppedStreamMessage = "The connection dropped. Nothing was confirmed. Try again."

    // Chat opens on the same conversation Nova is holding, including what was said in the room,
    // instead of a blank screen that hides context she can see
    func loadRecentConversation() async {
        guard !hasLoadedRecent else { return }
        hasLoadedRecent = true
        do {
            let rows = try await APIService.fetchHistory(limit: recentContextCount, offset: 0)
            // Anything sent while this was loading belongs after the older context
            messages = rows.map(ChatMessage.init(history:)) + messages
        } catch {
            // Chat works without context, and checkConnection is what reports an outage
            hasLoadedRecent = false
        }
    }

    func checkConnection() async {
        connection = .checking
        do {
            _ = try await APIService.fetchStatus()
            connection = .online
        } catch {
            connection = .offline
        }
    }

    // Returns the reply as the Pi saved it, empty when Nova chose not to answer, or nil when
    // the turn failed or its end never arrived. Talk Mode speaks what comes back.
    @discardableResult
    func send(text: String, channel: APIService.Channel = .text) async -> String? {
        // Add the user bubble immediately so the UI feels instant
        messages.append(ChatMessage(role: .user, text: text))
        turnStartedAt = Date()
        isTyping = true
        isResponding = true
        stage = nil
        errorMessage = nil
        lastTurnMadeRequest = false
        defer {
            isTyping = false
            isResponding = false
            stage = nil
        }

        // Everything streamed so far and the bubble showing it. The bubble is made on the
        // first delta, so a turn Nova answers with silence never leaves an empty one behind.
        var streamed = ""
        var bubble: UUID? = nil
        var sawEvent = false
        var reply: String? = nil
        let turn = APIService.ChatTurn(text: text, channel: channel,
                                       conversationID: conversationID, requestID: UUID(),
                                       proposalReceipt: proposalReceipts.removeValue(forKey: channel))

        do {
            for try await event in APIService.chatStream(turn) {
                sawEvent = true
                connection = .online

                switch event {
                case .delta(let piece):
                    streamed += piece
                    // The words are arriving, so the waiting indicator has nothing left to say
                    isTyping = false
                    stage = nil
                    bubble = write(streamed, into: bubble)

                case .stage(let words):
                    // A tool can start after Nova has already written a sentence, so the
                    // indicator comes back below that bubble rather than replacing it
                    stage = words
                    isTyping = true

                case .reset:
                    // What Nova says alongside a tool call is not part of the answer the tool
                    // produces, and it is not what the Pi saves, so the reader drops it too
                    streamed = ""
                    if let id = bubble { messages.removeAll { $0.id == id } }
                    bubble = nil
                    isTyping = true

                case .done(let final, let proposalReceipt, let link):
                    proposalReceipts[channel] = proposalReceipt
                    lastTurnMadeRequest = proposalReceipt != nil
                    // The canonical text, exactly as it went into history, including the lines
                    // the backend adds in code. An empty one is a real answer: not meant for her.
                    let trimmed = final.trimmingCharacters(in: .whitespacesAndNewlines)
                    _ = write(trimmed, into: bubble, link: link)
                    reply = trimmed
                    replyCount += 1

                case .failure(let reason):
                    errorMessage = reason.isEmpty ? "The turn failed on the Pi." : reason

                case .closed:
                    // Only a session turn sends this; the main chat has nothing to close
                    break
                }
            }
        } catch {
            // Only a missing stream route can fall back on a server without request receipts.
            if !sawEvent, case APIError.notFound = error {
                return await sendWithoutStreaming(turn)
            }
            if error is URLError { connection = .offline }
            // The words on screen were provisional until the final frame. A bubble such as
            // "Done. I saved the task." would claim an outcome nothing confirmed, so it goes.
            // No automatic retry: a deliberate retry reuses the request id and the backend
            // replay ledger answers it.
            if let id = bubble { messages.removeAll { $0.id == id } }
            if case APIError.streamEndedEarly = error {
                errorMessage = Self.droppedStreamMessage
            } else if error is URLError {
                errorMessage = Self.droppedStreamMessage
            } else {
                errorMessage = error.localizedDescription
            }
        }
        return reply
    }

    // The blocking route, one request and the whole reply at the end. The fallback for a
    // stream that never started.
    private func sendWithoutStreaming(_ turn: APIService.ChatTurn) async -> String? {
        do {
            let result = try await APIService.chat(turn)
            let reply = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
            proposalReceipts[turn.channel] = result.proposalReceipt
            lastTurnMadeRequest = result.proposalReceipt != nil
            connection = .online
            messages.append(ChatMessage(id: UUID(), role: .nova, text: reply, link: result.link))
            replyCount += 1
            return reply
        } catch {
            if error is URLError { connection = .offline }
            errorMessage = error.localizedDescription
            return nil
        }
    }

    // Puts the reply so far in its own bubble, making it on first use. ChatMessage is a value
    // type, so growing text means replacing the whole element, and reusing the id keeps
    // SwiftUI redrawing that bubble instead of animating in a new one per token.
    private func write(_ text: String, into existing: UUID?, link: TaskLink? = nil) -> UUID {
        if let id = existing, let index = messages.firstIndex(where: { $0.id == id }) {
            messages[index] = ChatMessage(id: id, role: .nova, text: text, link: link)
            return id
        }
        let message = ChatMessage(id: UUID(), role: .nova, text: text, link: link)
        messages.append(message)
        return message.id
    }
}
