import SwiftUI

// The layout around a scroll view with floating controls: the glass header on top, and the glass
// message bar (with an optional pinned approval card above it) at the bottom. Apply these to the
// ScrollView itself.
//
// Both are system safe area bars (iOS 26 safeAreaBar), so the scroll view insets its content by
// the bars' measured heights: the first item starts below the header, and the last ends above
// the message bar or the pinned card. Content still scrolls under the glass with the system's
// soft scroll edge effect. That effect alone leaves text readable behind the switch, so
// novaScrollEdgeFade also fades the content out before it reaches either bar: nothing shows
// through the glass at all, and nothing sits half hidden against the switch or the bar.
//
//     ScrollView { ... }
//         .novaScrollEdgeFade()
//         .novaHeaderBar { ... }
//         .novaMessageBar(isPinned: approval != nil) { ... } bar: { ... }
extension View {
    // Fades the scroll content out as it nears either bar: fully clear at the bar's edge,
    // ramping in over Theme.Glass.edgeFade inside the scroll area, read from the safe area the
    // bars create. The content gets a matching margin at both ends, so the first and last items
    // at rest are never dimmed. The mask only changes drawing; taps in the ramp still reach the
    // content. Apply it to the ScrollView before the bar modifiers, so it masks the content and
    // not the bars.
    func novaScrollEdgeFade() -> some View {
        contentMargins(.vertical, Theme.Glass.edgeFade, for: .scrollContent)
            .mask { ScrollEdgeMask() }
    }

    // The header: Today, the switch and Menu, or a back button and title
    func novaHeaderBar<Header: View>(@ViewBuilder _ header: () -> Header) -> some View {
        safeAreaBar(edge: .top, spacing: 0) {
            header()
                .padding(.horizontal, Theme.Space.margin)
                .padding(.top, Theme.Glass.headerTop)
                .padding(.bottom, Theme.Glass.headerBottom)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    // The message bar alone, floating over the content
    func novaMessageBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        novaMessageBar(isPinned: false, pinned: { EmptyView() }, bar: bar)
    }

    // The message bar with a card pinned above it while isPinned is true. The pinned card is the
    // solid approval card, never glass. While it is there the scroll area ends above the card: a
    // short fade into the page colour sits on top of the card (and is part of the inset, so
    // nothing at rest is dimmed), and the page colour fills from there to the bottom edge, so
    // nothing is ever visible behind or below the card.
    func novaMessageBar<Pinned: View, Bar: View>(isPinned: Bool,
                                                 @ViewBuilder pinned: () -> Pinned,
                                                 @ViewBuilder bar: () -> Bar) -> some View {
        safeAreaBar(edge: .bottom, spacing: 0) {
            VStack(spacing: Theme.Space.gap) {
                if isPinned { pinned() }
                bar()
            }
            .padding(.horizontal, Theme.Space.margin)
            .padding(.bottom, Theme.Glass.barBottom)
            .padding(.top, isPinned ? Theme.Glass.pinnedFade : 0)
            .background(alignment: .top) {
                if isPinned { PinnedBackdrop() }
            }
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
    }
}

// The page colour behind a pinned card and the message bar under it, rising out of a fade in the
// band just above the card so scrolling content softens before it meets the card's edge
private struct PinnedBackdrop: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Theme.background.opacity(0), Theme.background],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: Theme.Glass.pinnedFade)
            Theme.background
        }
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// Clear behind the bars, opaque over the visible scroll area, with a ramp inside each end. Reads the bars' heights from the safe area, then draws over the whole height,
// bars included.
private struct ScrollEdgeMask: View {
    var body: some View {
        GeometryReader { outer in
            let top = outer.safeAreaInsets.top
            let bottom = outer.safeAreaInsets.bottom
            let height = outer.size.height + top + bottom
            LinearGradient(stops: stops(height: height, top: top, bottom: bottom),
                           startPoint: .top, endPoint: .bottom)
                .frame(width: outer.size.width + outer.safeAreaInsets.leading
                              + outer.safeAreaInsets.trailing,
                       height: height)
                .offset(x: -outer.safeAreaInsets.leading, y: -top)
        }
    }

    private func stops(height: CGFloat, top: CGFloat, bottom: CGFloat) -> [Gradient.Stop] {
        guard height > 0 else { return [.init(color: .black, location: 0)] }
        // Clear behind each bar, ramping to fully shown over edgeFade inside the scroll area.
        // novaScrollEdgeFade adds the same margin to the content, so nothing at rest sits in a
        // ramp and nothing is dimmed until it scrolls toward a bar.
        let fade = Theme.Glass.edgeFade
        func at(_ y: CGFloat) -> CGFloat { min(max(y / height, 0), 1) }
        return [
            .init(color: .clear, location: 0),
            .init(color: .clear, location: at(top)),
            .init(color: .black, location: at(top + fade)),
            .init(color: .black, location: at(height - bottom - fade)),
            .init(color: .clear, location: at(height - bottom)),
            .init(color: .clear, location: 1),
        ]
    }
}
