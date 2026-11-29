import SwiftUI
import UIKit

// Keeps the edge swipe back working with the system navigation bar hidden.
//
// Every screen in Nova hides the system bar and draws its own round back button. UIKit ties the
// interactive pop gesture (the swipe from the left edge that follows the finger and can be
// abandoned halfway) to the bar, so hiding the bar leaves the gesture's delegate refusing it.
// The gesture itself is still there. This puts the navigation controller back in charge of its
// own delegate and lets the gesture begin whenever there is a screen to go back to. On the root
// screen it must not begin, or a swipe there would freeze the stack.
//
// SwiftUI's NavigationStack is a UINavigationController underneath, so one extension covers every
// stack in the app. DEBUG builds can ask NavigationSwipeBack.report() whether the gesture is
// enabled on the topmost controller.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}

#if DEBUG
enum NavigationSwipeBack {
    // One line about the stack on screen: how deep it is, and whether the edge swipe would begin
    @MainActor
    static func report() -> String {
        guard let nav = topNavigationController() else { return "no navigation controller found" }
        let gesture = nav.interactivePopGestureRecognizer
        let delegateIsNav = (gesture?.delegate as AnyObject?) === nav
        let begins = gesture.map { nav.gestureRecognizerShouldBegin($0) } ?? false
        return "depth=\(nav.viewControllers.count) barHidden=\(nav.isNavigationBarHidden) "
            + "gestureEnabled=\(gesture?.isEnabled ?? false) delegateIsNav=\(delegateIsNav) begins=\(begins)"
    }

    @MainActor
    private static func topNavigationController() -> UINavigationController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let root = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return nil }
        return find(in: root)
    }

    @MainActor
    private static func find(in controller: UIViewController) -> UINavigationController? {
        if let presented = controller.presentedViewController, let found = find(in: presented) { return found }
        if let nav = controller as? UINavigationController { return nav }
        for child in controller.children {
            if let found = find(in: child) { return found }
        }
        return nil
    }
}
#endif
