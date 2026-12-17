import SwiftUI

/// Alice's name and state in her chat's header: the orb, her name, and what
/// she is doing in words. Its own view so that reading the store's state
/// redraws only this, not the whole chat, while replies stream.
struct AlicePresenceHeader: View {
    @Environment(AppStore.self) private var store
    let zoom: Namespace.ID
    let onTap: () -> Void

    var body: some View {
        let state = store.presenceState(store.newsDigest)
        Button(action: onTap) {
            VStack(spacing: 3) {
                AlicePresenceOrb(state: state, size: 34)
                    .matchedTransitionSource(id: "alice-avatar", in: zoom)
                    .padding(.bottom, 2)
                Text(verbatim: "Alice")
                    .font(.footnote.weight(.semibold))
                Text(state.caption)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                    .lineLimit(1)
            }
            .frame(minWidth: 120, minHeight: 44)
            .contentShape(.rect)
            // A header, not reading text: past this size it ran over the
            // transcript. The large content viewer shows it in full.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer {
            Text(verbatim: "Alice · \(state.caption)")
        }
        .animation(Motion.settle, value: state)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens Alice’s settings")
        .accessibilityIdentifier("chat.presence")
    }
}

/// The aura behind the top of a chat: Alice's colours in her own chats, the
/// agent's colour in an agent's.
struct ChatAuraLayer: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    /// The agent whose chat this is; nil for Alice's.
    let agent: String?

    var body: some View {
        Group {
            if let agent {
                RadialGradient(
                    colors: [store.mark(for: agent).color.opacity(scheme == .dark ? 0.26 : 0.18), .clear],
                    center: UnitPoint(x: 0.5, y: -0.05), startRadius: 0, endRadius: 340
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            } else {
                PresenceAura(state: store.presenceState(store.newsDigest))
            }
        }
        .frame(height: 360)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// The compact notice and the sheet it opens, reading the store on its own.
struct NewsNoticeHost: View {
    @Environment(AppStore.self) private var store
    @State private var showing = false

    var body: some View {
        let digest = store.newsDigest
        NewsNotice(digest: digest) { showing = true }
            .animation(Motion.settle, value: digest.count)
            .sheet(isPresented: $showing) {
                NewsSheet(digest: store.newsDigest) { item in store.open(item) }
                    .preferredColorScheme(store.theme.colorScheme)
            }
    }
}
