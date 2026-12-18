import SwiftUI

/// The places of Alice's home, a tap apart: her chat, the feed, ideas and the
/// library (redesign 2026-12, Muse as the reference for simplicity). Agents,
/// sessions, routines and Hermes stay in the drawer, out of the way.
enum HomeTab: String, CaseIterable, Identifiable {
    case chat, feed, ideas, library
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .chat: "bubble.left"
        case .feed: "rectangle.stack"
        case .ideas: "lightbulb"
        case .library: "square.grid.2x2"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .chat: "Chat"
        case .feed: "Feed"
        case .ideas: "Ideas"
        case .library: "Library"
        }
    }
}

/// Icons only, as in the apps it follows: four places need no captions, and
/// VoiceOver reads each by name.
///
/// The selection is a lens of glass, as in the system's iOS 26 tab bars: it
/// follows the finger along the bar, swells a little while held, and settles
/// on the nearest place when let go. A tap moves it straight there.
struct AliceTabBar: View {
    @Binding var selection: HomeTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where each bar on screen is, in window coordinates. There can be two
    /// at once — the chat's, kept built while a page covers it, and the
    /// page's — so each keeps its own entry: one leaving must not clear the
    /// other's. A drag that starts on any of them is the bar's, and the
    /// drawer's pan leaves it alone (`RootView`).
    @MainActor private static var frames: [UUID: CGRect] = [:]
    @State private var id = UUID()

    /// Whether a drag starting here belongs to a tab bar. Takes in the margin
    /// around it, where a thumb sliding along the bar easily starts.
    @MainActor static func owns(_ point: CGPoint) -> Bool {
        frames.values.contains { $0.insetBy(dx: -24, dy: -14).contains(point) }
    }

    /// The lens's centre while a finger holds it; nil at rest.
    @State private var dragX: CGFloat?
    @State private var width: CGFloat = 0

    private static let inset: CGFloat = 5
    private static let height: CGFloat = 48
    private var tabs: [HomeTab] { HomeTab.allCases }
    private var segment: CGFloat { max((width - Self.inset * 2) / CGFloat(tabs.count), 1) }

    private func centre(of tab: HomeTab) -> CGFloat {
        Self.inset + segment * (CGFloat(tabs.firstIndex(of: tab) ?? 0) + 0.5)
    }

    private func tab(at x: CGFloat) -> HomeTab {
        let index = Int(((x - Self.inset) / segment).rounded(.down))
        return tabs[min(max(index, 0), tabs.count - 1)]
    }

    /// The tab under the lens: where the finger is while held.
    private var lit: HomeTab { dragX.map(tab(at:)) ?? selection }

    var body: some View {
        let held = dragX != nil
        let lensX = min(max(dragX ?? centre(of: selection), Self.inset + segment / 2),
                        width - Self.inset - segment / 2)
        ZStack(alignment: .leading) {
            Capsule()
                .fill(.primary.opacity(held ? 0.12 : 0.09))
                .frame(width: segment, height: Self.height)
                .glassEffect(.regular.interactive(), in: .capsule)
                .scaleEffect(held && !reduceMotion ? 1.14 : 1)
                .offset(x: lensX - segment / 2)
                .animation(held ? .interactiveSpring(response: 0.18, dampingFraction: 0.86)
                                : .spring(response: 0.34, dampingFraction: 0.78), value: lensX)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: held)
                .accessibilityHidden(true)
            HStack(spacing: 0) {
                ForEach(tabs) { tab in
                    Image(systemName: tab.symbol)
                        .symbolVariant(lit == tab ? .fill : .none)
                        .font(.system(size: 19, weight: .medium))
                        .scaleEffect(held && lit == tab && !reduceMotion ? 1.12 : 1)
                        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: lit)
                        .frame(maxWidth: .infinity, minHeight: Self.height)
                        .contentShape(.rect)
                        .accessibilityElement()
                        .accessibilityLabel(Text(tab.title))
                        .accessibilityAddTraits(selection == tab ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { choose(tab) }
                        .accessibilityIdentifier("tab.\(tab.rawValue)")
                }
            }
            .padding(.horizontal, Self.inset)
        }
        .padding(.vertical, Self.inset)
        .frame(maxWidth: .infinity)
        .contentShape(.capsule)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    // A finger that has not moved yet is a tap in the making:
                    // the lens waits for it to travel before it follows.
                    if dragX != nil || abs(value.translation.width) > 6 {
                        if dragX == nil { Haptic.soft.play() }
                        let previous = dragX.map(tab(at:))
                        dragX = value.location.x
                        if let previous, previous != tab(at: value.location.x) { Haptic.soft.play() }
                    }
                }
                .onEnded { value in
                    let target = tab(at: value.location.x)
                    dragX = nil
                    choose(target)
                }
        )
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            Self.frames[id] = frame
            width = frame.width
        }
        .onDisappear { Self.frames[id] = nil }
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 20)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func choose(_ tab: HomeTab) {
        guard tab != selection else { return }
        Haptic.soft.play()
        withMotion(Motion.quick) { selection = tab }
    }
}
