import Foundation

// Where a Talk Mode turn is. TalkSession.Phase is this type.
enum TalkPhase {
    case starting, listening, thinking, speaking, waiting, stopped
}
