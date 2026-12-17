import Foundation

/// What is new elsewhere while the person is in a chat: decisions waiting on
/// them, replies that arrived in other chats, and things that need a look.
/// Feeds the compact notice above the chat and the sheet it opens.
///
/// Pure: built from plain inputs so it can be checked without a store. Each
/// request is counted once, however many places mention it, and two distinct
/// decisions in the same chat stay two.
struct NewsDigest: Equatable, Sendable {
    struct Item: Identifiable, Equatable, Sendable {
        enum Kind: Sendable { case decision, finished, review }
        let id: String
        let kind: Kind
        let title: String
        /// Who it is from: an agent or a chat's name.
        let source: String
        /// The chat that holds it; nil opens Activity instead.
        let conversationID: String?
    }

    struct Chat: Sendable {
        var id: String
        var name: String
        /// Pending approvals: a stable identity (request or run) and a title.
        var approvals: [(id: String, title: String)] = []
        /// Unanswered questions an agent asked here.
        var questions: [(id: String, title: String)] = []
        var unseenReply = false
    }

    var decisions: [Item] = []
    var finished: [Item] = []
    var reviews: [Item] = []
    /// Hermes cannot be reached: states may be out of date.
    var offline = false

    var isEmpty: Bool { decisions.isEmpty && finished.isEmpty && reviews.isEmpty }
    var count: Int { decisions.count + finished.count + reviews.count }

    /// - Parameters:
    ///   - activeID: the chat on screen; what it holds is already in view.
    ///   - health: components that want attention now (`AppStore.attention`).
    static func build(
        chats: [Chat], activeID: String?, health: [(id: String, title: String)], offline: Bool
    ) -> NewsDigest {
        var digest = NewsDigest(offline: offline)
        var seen = Set<String>()
        for chat in chats where chat.id != activeID {
            for approval in chat.approvals where seen.insert("approval:" + approval.id).inserted {
                digest.decisions.append(Item(
                    id: "approval:" + approval.id, kind: .decision, title: approval.title,
                    source: chat.name, conversationID: chat.id
                ))
            }
            for question in chat.questions where seen.insert("question:" + question.id).inserted {
                digest.decisions.append(Item(
                    id: "question:" + question.id, kind: .decision, title: question.title,
                    source: chat.name, conversationID: chat.id
                ))
            }
            if chat.unseenReply {
                digest.finished.append(Item(
                    id: "reply:" + chat.id, kind: .finished,
                    title: String(localized: "New reply"), source: chat.name, conversationID: chat.id
                ))
            }
        }
        for issue in health where seen.insert("health:" + issue.id).inserted {
            digest.reviews.append(Item(
                id: "health:" + issue.id, kind: .review, title: issue.title,
                source: String(localized: "Activity"), conversationID: nil
            ))
        }
        return digest
    }

    /// The notice's words: "2 decisions · 1 reply". Nil when there is nothing.
    var summary: [(kind: Item.Kind, text: String)] {
        var parts: [(Item.Kind, String)] = []
        if !decisions.isEmpty {
            parts.append((.decision, decisions.count == 1
                ? String(localized: "1 decision")
                : String(localized: "\(decisions.count) decisions")))
        }
        if !finished.isEmpty {
            parts.append((.finished, finished.count == 1
                ? String(localized: "1 reply")
                : String(localized: "\(finished.count) replies")))
        }
        if !reviews.isEmpty {
            parts.append((.review, reviews.count == 1
                ? String(localized: "1 to review")
                : String(localized: "\(reviews.count) to review")))
        }
        return parts.map { (kind: $0.0, text: $0.1) }
    }
}
