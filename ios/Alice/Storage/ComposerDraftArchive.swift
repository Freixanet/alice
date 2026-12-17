import CryptoKit
import Foundation

/// Unsent work belongs to a conversation, including selected mentions.
struct ComposerDraft: Equatable, Sendable {
    var text = ""
    var mentions: [DraftMention] = []
    var attachments: [Attachment] = []

    var isEmpty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && attachments.isEmpty
    }

    /// A saved draft that could not be read at first, joined with what was
    /// typed in its chat meanwhile. Neither is dropped: the saved words come
    /// first, the new ones after a blank line, and attachments are combined.
    static func merging(stored: ComposerDraft, typed: ComposerDraft) -> ComposerDraft {
        if typed.isEmpty || typed == stored { return stored }
        if stored.isEmpty { return typed }
        var result = stored
        let newWords = !typed.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if newWords, typed.text != stored.text {
            let separator = stored.text.isEmpty ? "" : "\n\n"
            let offset = (stored.text + separator).utf16.count
            result.text = stored.text + separator + typed.text
            result.mentions += typed.mentions.map { mention in
                var moved = mention
                moved.location += offset
                return moved
            }
        }
        result.attachments += typed.attachments.filter { item in
            !stored.attachments.contains { $0.id == item.id }
        }
        return result
    }
}

/// Uses the conversation file store, keeping image bytes out of preferences.
/// Text edits do not re-encode or rewrite unchanged attachments.
///
/// A draft is two values that must change together: its words and its files.
/// The store writes one key at a time, so the record that holds the words also
/// names the attachment file it belongs with. Attachments go first, under a key
/// derived from their bytes; the record is written last, in one atomic write,
/// and only then is the previous attachment file removed. An interruption at
/// any point leaves either the old pair or the new one — never text from one
/// save with files from another.
///
/// Records written before this layout (no `version`) keep their attachments
/// under `<key>.attachments`; they are read as they are and moved to the new
/// layout by their next successful save.
final class ComposerDraftArchive {
    private struct TextRecord: Codable {
        var text: String
        var mentions: [DraftMention]
        /// 2 for records that name their attachment file. Absent in older ones.
        var version: Int?
        /// The key of the attachment file saved with this text; nil when none.
        var attachments: String?
    }

    private let storage: ConversationStorage
    private var saved: [String: ComposerDraft] = [:]
    /// The attachment file each loaded or saved record names.
    private var committedAttachments: [String: String] = [:]
    /// Chats whose stored draft could not be read: nothing is written over it
    /// until a later `load` succeeds.
    private(set) var unreadable: Set<String> = []
    /// Chats whose old-layout attachment file has already been cleared.
    private var migrated: Set<String> = []

    enum Failure: Error { case unreadable, writeFailed }

    init(storage: ConversationStorage) { self.storage = storage }

    static func key(_ id: String) -> String {
        ConversationArchive.recordKey(for: id) + ".draft"
    }

    /// Where drafts written before 2026-12 keep their attachments.
    static func legacyAttachmentsKey(_ id: String) -> String { key(id) + ".attachments" }

    /// Reads the saved draft. A missing draft is empty; one that cannot be read
    /// throws, so the caller never mistakes an I/O failure for "nothing saved".
    /// After a failure, calling again re-reads the store.
    func load(_ id: String, legacyText: String? = nil) throws -> ComposerDraft {
        if !unreadable.contains(id), let cached = saved[id] { return cached }
        do {
            let key = Self.key(id)
            let record = try storage.readData(forKey: key).map {
                try JSONDecoder().decode(TextRecord.self, from: $0)
            }
            var attachmentKey: String?
            let attachments: [Attachment]
            if let record, record.version != nil {
                attachmentKey = record.attachments
                if let named = record.attachments, let data = try storage.readData(forKey: named) {
                    attachments = try JSONDecoder().decode([Attachment].self, from: data)
                } else {
                    // A named file that is absent (not unreadable) has nothing left to keep:
                    // the words still come back.
                    attachments = []
                    if record.attachments != nil { attachmentKey = nil }
                }
            } else {
                attachments = try storage.readData(forKey: Self.legacyAttachmentsKey(id)).map {
                    try JSONDecoder().decode([Attachment].self, from: $0)
                } ?? []
            }
            let value = ComposerDraft(
                text: record?.text ?? legacyText ?? "",
                mentions: record?.mentions ?? [], attachments: attachments
            )
            unreadable.remove(id)
            saved[id] = value
            committedAttachments[id] = attachmentKey
            return value
        } catch {
            unreadable.insert(id)
            throw Failure.unreadable
        }
    }

    func save(_ value: ComposerDraft, for id: String) throws {
        guard !unreadable.contains(id) else { throw Failure.unreadable }
        // What is already stored must be known before anything is replaced.
        if saved[id] == nil { _ = try load(id) }
        defer { consumeStorageFailure() }
        let key = Self.key(id)
        let previous = committedAttachments[id]
        var attachmentKey: String?
        var written: String?
        if !value.attachments.isEmpty {
            if saved[id]?.attachments == value.attachments, let previous {
                attachmentKey = previous
            } else {
                let data = try JSONEncoder().encode(value.attachments)
                let named = key + ".attachments." + Self.digest(data)
                if named != previous, storage.data(forKey: named) != data {
                    try write(data, key: named)
                    written = named
                }
                attachmentKey = named
            }
        }
        let record = TextRecord(
            text: value.text, mentions: value.mentions, version: 2, attachments: attachmentKey
        )
        do {
            try write(JSONEncoder().encode(record), key: key)
        } catch {
            // The old record still names the old file; the new one is unreferenced.
            if let written { storage.removeObject(forKey: written) }
            throw error
        }
        saved[id] = value
        committedAttachments[id] = attachmentKey
        if let previous, previous != attachmentKey { storage.removeObject(forKey: previous) }
        if !migrated.contains(id) {
            storage.removeObject(forKey: Self.legacyAttachmentsKey(id))
            migrated.insert(id)
        }
    }

    func remove(_ id: String) {
        defer { consumeStorageFailure() }
        let key = Self.key(id)
        var named = committedAttachments[id]
        if named == nil, let data = storage.data(forKey: key),
           let record = try? JSONDecoder().decode(TextRecord.self, from: data) {
            named = record.attachments
        }
        saved[id] = nil
        committedAttachments[id] = nil
        unreadable.remove(id)
        storage.removeObject(forKey: key)
        storage.removeObject(forKey: Self.legacyAttachmentsKey(id))
        if let named { storage.removeObject(forKey: named) }
    }

    private func write(_ data: Data, key: String) throws {
        guard storage.data(forKey: key) != data else { return }
        storage.set(data, forKey: key)
        guard storage.data(forKey: key) == data else { throw Failure.writeFailed }
    }

    /// The file store remembers the first failed write for whoever asks next.
    /// A draft's failure is reported here, by throwing; left behind, it would
    /// be read later as a failure to save the conversations.
    private func consumeStorageFailure() {
        _ = (storage as? FileConversationStorage)?.takeFailure()
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}
