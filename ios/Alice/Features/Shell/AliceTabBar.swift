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
struct AliceTabBar: View {
    @Binding var selection: HomeTab
    @Namespace private var highlight

    /// Where the bar is on screen, in window coordinates, or `.zero` while it
    /// is not shown. A drag that starts on it is the bar's: the drawer's pan
    /// leaves it alone (`RootView`).
    @MainActor static var frame: CGRect = .zero

    var body: some View {
        HStack(spacing: 0) {
            ForEach(HomeTab.allCases) { tab in
                Button {
                    guard selection != tab else { return }
                    Haptic.soft.play()
                    withMotion(Motion.quick) { selection = tab }
                } label: {
                    Image(systemName: tab.symbol)
                        .symbolVariant(selection == tab ? .fill : .none)
                        .font(.system(size: 19, weight: .medium))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background {
                            if selection == tab {
                                Capsule()
                                    .fill(.primary.opacity(0.09))
                                    .matchedGeometryEffect(id: "tab", in: highlight)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(tab.title))
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
                .accessibilityIdentifier("tab.\(tab.rawValue)")
            }
        }
        .padding(5)
        // Sliding a finger along the bar moves the selection with it, as the
        // system's tab bars do; the buttons still answer a plain tap.
        .simultaneousGesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .local)
                .onChanged { value in select(at: value.location.x) }
        )
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { Self.frame = $0 }
        .onDisappear { Self.frame = .zero }
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, 20)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func select(at x: CGFloat) {
        let width = Self.frame.width - 10
        guard width > 0 else { return }
        let tabs = HomeTab.allCases
        let index = min(max(Int((x - 5) / (width / CGFloat(tabs.count))), 0), tabs.count - 1)
        let tab = tabs[index]
        guard tab != selection else { return }
        Haptic.soft.play()
        withMotion(Motion.quick) { selection = tab }
    }
}
