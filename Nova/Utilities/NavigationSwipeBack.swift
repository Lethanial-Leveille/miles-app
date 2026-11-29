import SwiftUI
import UIKit
import ObjectiveC

// Keeps the edge swipe back working with the system navigation bar hidden.
//
// Every screen in Nova hides the system bar and draws its own round back button. UIKit ties the
// interactive pop gesture (the swipe from the left edge that follows the finger and can be
// abandoned halfway) to the bar, so hiding the bar leaves the gesture's delegate refusing it.
// The gesture itself is still there.
//
// The fix is scoped to HomeShell's one NavigationStack and nothing else: NavigationSwipeBackHook
// is a zero size background view in the stack's screens. When it appears it finds the stack's
// UINavigationController and gives its pop gesture a delegate that lets it begin when there is a
// screen to go back to and no transition is already running. It is applied again each time a
// screen appears or lays out, in case SwiftUI has reset it. System sheets and any other stack in
// the app are never touched.
struct NavigationSwipeBackHook: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Hook { Hook() }
    func updateUIViewController(_ controller: Hook, context: Context) { controller.apply() }

    final class Hook: UIViewController {
        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
        }
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            apply()
        }
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            apply()
        }
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            apply()
        }
        func apply() {
            if let nav = navigationController { NavigationSwipeBack.install(on: nav) }
        }
    }
}

enum NavigationSwipeBack {
    // The delegate. One per navigation controller, kept alive by the controller itself, because
    // a gesture's delegate is only a weak reference.
    final class Delegate: NSObject, UIGestureRecognizerDelegate {
        weak var navigation: UINavigationController?

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let nav = navigation else { return false }
            // Never on the root screen, where a swipe would freeze the stack, and never while a
            // push or pop is already running
            return nav.viewControllers.count > 1 && nav.transitionCoordinator == nil
        }
    }

    nonisolated(unsafe) private static var key = 0

    @MainActor
    static func install(on nav: UINavigationController) {
        let delegate: Delegate
        if let existing = objc_getAssociatedObject(nav, &key) as? Delegate {
            delegate = existing
        } else {
            delegate = Delegate()
            delegate.navigation = nav
            objc_setAssociatedObject(nav, &key, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        if let gesture = nav.interactivePopGestureRecognizer, gesture.delegate !== delegate {
            gesture.delegate = delegate
        }
    }

    #if DEBUG
    // One line about the stack on screen: how deep it is, and whether the edge swipe would begin
    @MainActor
    static func report() -> String {
        guard let nav = topNavigationController() else { return "no navigation controller found" }
        let gesture = nav.interactivePopGestureRecognizer
        let delegate = gesture?.delegate as? Delegate
        let begins = gesture.map { delegate?.gestureRecognizerShouldBegin($0) ?? false } ?? false
        return "depth=\(nav.viewControllers.count) barHidden=\(nav.isNavigationBarHidden) "
            + "gestureEnabled=\(gesture?.isEnabled ?? false) ours=\(delegate != nil) begins=\(begins)"
    }

    @MainActor
    private static func topNavigationController() -> UINavigationController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let root = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return nil }
        return find(in: root)
    }

    @MainActor
    private static func find(in controller: UIViewController) -> UINavigationController? {
        if let nav = controller as? UINavigationController { return nav }
        for child in controller.children {
            if let found = find(in: child) { return found }
        }
        return nil
    }
    #endif
}
