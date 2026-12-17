import SwiftUI

/// The agents Alice works with, one tap from their chat. Each keeps its own
/// colour; a dot says it is working (Alice's violet) or wrote since you last
/// looked (coral). The Agents row below still leads to the full page.
struct DrawerCrew: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Your team")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 24)
            ScrollView(.horizontal) {
                HStack(spacing: Space.m) {
                    ForEach(store.crew.prefix(12), id: \.name) { bot in
                        member(bot)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.bottom, Space.m)
        // Names under faces have about 60pt: at the largest sizes they were
        // one letter. VoiceOver reads each name whole.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityIdentifier("sidebar.crew")
    }

    private func member(_ bot: BotRow) -> some View {
        let name = store.botCurrentName(for: bot)
        let working = store.isBotWorking(bot.name)
        let unread = store.isBotUnread(bot.name)
        return Button {
            store.openBotConversation(for: bot)
            onDismiss()
        } label: {
            VStack(spacing: Space.xxs) {
                BotMarkView(mark: store.mark(for: bot.name), size: 44)
                    .frame(width: 52, height: 52)
                    .overlay(alignment: .topTrailing) {
                        if working || unread {
                            Circle()
                                .fill(working ? Palette.presence[0] : Palette.attention(scheme))
                                .frame(width: 11, height: 11)
                                .overlay(Circle().stroke(Palette.card(scheme), lineWidth: 2))
                        }
                    }
                Text(name)
                    .font(.caption2)
                    .lineLimit(1)
                    .frame(maxWidth: 60)
                    .foregroundStyle(.primary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(working ? Text("Working") : unread ? Text("New reply") : Text(""))
        .accessibilityIdentifier("sidebar.crew.\(bot.name)")
    }
}
