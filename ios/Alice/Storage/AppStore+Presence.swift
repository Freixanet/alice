import Foundation

/// The redesign's at-a-glance state — Alice's presence and what is new —
/// read from the store without adding to `AppStore.swift` itself.
extension AppStore {
    /// What is new outside the chat on screen.
    ///
    /// Read while replies stream, so it stays cheap: approvals are looked for
    /// only among each chat's latest messages (a pending one is always near
    /// the end), and questions only when some event actually carries one.
    var newsDigest: NewsDigest {
        let anyQuestions = activity.contains { $0.isActionable && !$0.questions.isEmpty }
        let chats = conversations.map { chat in
            NewsDigest.Chat(
                id: chat.id,
                name: displayTitle(for: chat),
                approvals: chat.messages.suffix(30).compactMap { message in
                    guard let approval = message.approval, approval.resolving != true else { return nil }
                    return (approval.requestID ?? approval.runID, approval.title)
                },
                questions: anyQuestions ? pendingQuestions(in: chat.id).map { ($0.id, $0.title) } : [],
                unseenReply: unseenReplies.contains(chat.id)
            )
        }
        return NewsDigest.build(
            chats: chats, activeID: activeID,
            health: attention.map { ($0.id, $0.title) },
            offline: !isConnected && !gatewayURL.isEmpty
        )
    }

    /// Alice's state for her orb: offline first, then what waits on the
    /// person, then work under way.
    func presenceState(_ digest: NewsDigest) -> AlicePresenceState {
        if !isConnected && !gatewayURL.isEmpty { return .offline }
        let waiting = digest.decisions.count
        if waiting > 0 { return .needsYou(waiting) }
        if let today = todayConversationID, sendingConversations.contains(today) { return .thinking }
        let working = cachedBots.filter { !$0.isDefault && isBotWorking($0.name) }.count
        let errands = errandBoard.errands.filter { $0.status == .working }.count
        if working + errands > 0 { return .working(agents: working + errands) }
        return .idle
    }

    /// Agents for the drawer's crew row: pinned first, then the rest, without
    /// Alice herself.
    var crew: [BotRow] {
        let agents = cachedBots.filter { !$0.isDefault && $0.name != Self.todayProfile }
        let pinned = agents.filter { pinnedBots.contains($0.name) }
        let others = agents.filter { !pinnedBots.contains($0.name) }
        return pinned + others
    }

    /// Opens what a news item points at: its chat, or Activity.
    func open(_ item: NewsDigest.Item) {
        if let id = item.conversationID, conversations.contains(where: { $0.id == id }) {
            showingBots = false
            showingNotes = false
            showingAgenda = false
            showingGoals = false
            activeID = id
        } else {
            requestedDestination = .activity
        }
    }
}
