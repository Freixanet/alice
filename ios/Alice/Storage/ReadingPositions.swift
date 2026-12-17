import Foundation

/// Where the reader was in one conversation: the message at the top of what
/// they could see, and where the laid-out window of the transcript began.
struct ReadingPosition: Codable, Equatable, Sendable {
    var messageID: String
    /// The first message laid out (`TranscriptView.firstShownID`), so a point
    /// reached through "Show earlier messages" is laid out again on return.
    var windowStartID: String?
    var savedAt: Date

    init(messageID: String, windowStartID: String? = nil, savedAt: Date = Date()) {
        self.messageID = messageID
        self.windowStartID = windowStartID
        self.savedAt = savedAt
    }

    private enum CodingKeys: String, CodingKey { case messageID, windowStartID, savedAt }

    /// Only the message is required, so records written by an older or newer
    /// layout still read.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        messageID = try container.decode(String.self, forKey: .messageID)
        windowStartID = try container.decodeIfPresent(String.self, forKey: .windowStartID)
        savedAt = try container.decodeIfPresent(Date.self, forKey: .savedAt) ?? .distantPast
    }
}

/// Each conversation's reading point, so leaving a chat — for an agent's chat,
/// another page, the lock screen or a relaunch — and coming back reopens it
/// where the reader was, not at the latest message.
///
/// Only a reader who has scrolled away from the end has a point: at the end,
/// the chat opens at the end as before and nothing is kept. A point is a
/// message id, never content. Kept in preferences, for the most recently
/// read conversations only (`limit`). It is a convenience, not the person's
/// data: a record that cannot be read is skipped and the chat opens at the end.
@MainActor
final class ReadingPositions {
    static let defaultsKey = "alice.chat.readingPositions"
    static let limit = 50

    /// Where to return to, resolved against the transcript as it is now.
    struct RestorePoint: Equatable, Sendable {
        /// The message to bring to the top.
        let anchorID: String
        /// Index of the first message to lay out; never after the anchor.
        let windowStart: Int
    }

    private let defaults: UserDefaults
    private(set) var entries: [String: ReadingPosition]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        entries = Self.decode(defaults.data(forKey: Self.defaultsKey))
    }

    /// The saved point for a conversation, if its message is still in the
    /// transcript. `messageIDs` are the presented messages in order;
    /// `defaultWindowStart` is where the transcript would otherwise begin.
    /// Nil — open at the end — when nothing is saved or the message is gone.
    func restorePoint(for conversationID: String, messageIDs: [String], defaultWindowStart: Int) -> RestorePoint? {
        guard let saved = entries[conversationID],
              let anchor = messageIDs.firstIndex(of: saved.messageID)
        else { return nil }
        var start = min(max(defaultWindowStart, 0), anchor)
        if let windowStartID = saved.windowStartID,
           let stored = messageIDs.firstIndex(of: windowStartID), stored < start {
            start = stored
        }
        return RestorePoint(anchorID: saved.messageID, windowStart: start)
    }

    /// Records the reader's point; nil clears it (they are at the end).
    func save(_ conversationID: String, anchorID: String?, windowStartID: String?, now: Date = Date()) {
        guard let anchorID else {
            clear(conversationID)
            return
        }
        if let current = entries[conversationID],
           current.messageID == anchorID, current.windowStartID == windowStartID {
            return
        }
        entries[conversationID] = ReadingPosition(messageID: anchorID, windowStartID: windowStartID, savedAt: now)
        if entries.count > Self.limit {
            let oldest = entries.sorted { $0.value.savedAt > $1.value.savedAt }.dropFirst(Self.limit).map(\.key)
            for key in oldest { entries[key] = nil }
        }
        persist()
    }

    /// Forgets a conversation's point, so it opens at its latest message.
    func clear(_ conversationID: String) {
        guard entries.removeValue(forKey: conversationID) != nil else { return }
        persist()
    }

    /// The first of the visible messages in transcript order: the top of what
    /// the reader could see.
    static func topmost(visible: Set<String>, in order: [String]) -> String? {
        guard !visible.isEmpty else { return nil }
        return order.first { visible.contains($0) }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }

    /// Reads each record on its own: one that cannot be read is skipped.
    private static func decode(_ data: Data?) -> [String: ReadingPosition] {
        guard let data,
              let records = try? JSONDecoder().decode([String: Lossy].self, from: data)
        else { return [:] }
        return records.compactMapValues(\.value)
    }

    private struct Lossy: Decodable {
        let value: ReadingPosition?
        init(from decoder: Decoder) throws { value = try? ReadingPosition(from: decoder) }
    }
}
