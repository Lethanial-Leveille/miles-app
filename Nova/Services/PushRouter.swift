import Combine
import SwiftUI

// The one place a tapped push or nova:// link is held and shown. The tap is stored here and
// consumed once, when MainTabView is on screen; the sheet it opens is a single value, so the
// approvals, error and session screens can never be asked for at the same time.
@MainActor
final class PushRouter: ObservableObject {
    static let shared = PushRouter()

    @Published private(set) var hold = PushHold()

    var presented: PushPresentation? { hold.presented }

    // For the sheet: iOS clears it when the sheet is swiped away
    var presentedBinding: Binding<PushPresentation?> {
        // The sequence is read when the binding is made, for the sheet it shows. A nil written
        // late by an older sheet must not clear a newer presentation.
        let seq = hold.presentationSeq
        return Binding(get: { self.hold.presented },
                       set: { if $0 == nil { self.hold.dismiss(ifSeq: seq) } })
    }

    func deliver(_ route: PushRoute) {
        guard route != .none else { return }
        hold.store(route)
        PushLog.stored(route, tabReady: hold.tabReady)
        drain()
    }

    // MainTabView is up. The short wait lets its first frame finish before a sheet is asked
    // for, because a sheet requested in the same pass that creates its view can be dropped.
    func tabAppeared() async {
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        hold.tabAppeared()
        drain()
    }

    func tabGone() {
        hold.tabGone()
        PushLog.note("tab view gone, sheet cleared")
    }

    func dismiss() { hold.dismiss() }

    private func drain() {
        guard let route = hold.consume() else { return }
        PushLog.consumed(route)
        switch route {
        case .openApproval(let id): ApprovalRouter.shared.select(id)
        case .sessionList: SessionRouter.shared.wantsList = true
        default: break
        }
        if let shown = hold.presented { PushLog.presented(shown.name) }
    }
}
