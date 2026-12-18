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
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, 20)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
