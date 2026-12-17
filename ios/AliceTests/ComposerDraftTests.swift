import XCTest
@testable import Alice

@MainActor
final class ComposerDraftTests: XCTestCase {
    private func fixture(_ check: (AppStore, UserDefaults) throws -> Void) throws {
        let suite = "alice.drafts-test.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try check(AppStore(defaults: defaults), defaults)
    }

    private var file: Attachment {
        Attachment(id: "file-1", name: "notes.txt", mime: "text/plain", kind: .file, data: Data("Keep me".utf8))
    }

    func testNewChatStartsEmptyAndReturningRestoresTextMentionsAndAttachments() throws {
        try fixture { store, _ in
            let original = try XCTUnwrap(store.activeID)
            store.draft = "Forge, help me"
            let mention = DraftMention(display: "Forge", slug: "forja", location: 0)
            store.draftMentions = [mention]
            store.draftAttachments = [file]
            store.newChat()
            XCTAssertEqual(store.draft, "")
            XCTAssertTrue(store.draftMentions.isEmpty)
            XCTAssertTrue(store.draftAttachments.isEmpty)
            // Search, notifications and agent navigation also set activeID.
            store.activeID = original
            XCTAssertEqual(store.draft, "Forge, help me")
            XCTAssertEqual(store.draftMentions, [mention])
            XCTAssertEqual(store.draftAttachments, [file])
        }
    }

    func testForegroundDraftSurvivesClosingAndReopeningTheApp() throws {
        try fixture { store, defaults in
            let id = try XCTUnwrap(store.activeID)
            store.draft = "Forge, help me"
            let mention = DraftMention(display: "Forge", slug: "forja", location: 0)
            store.draftMentions = [mention]
            store.draftAttachments = [file]
            store.persistConversationsImmediately()
            let reopened = AppStore(defaults: defaults)
            reopened.openChat(id)
            XCTAssertEqual(reopened.draft, "Forge, help me")
            XCTAssertEqual(reopened.draftMentions, [mention])
            XCTAssertEqual(reopened.draftAttachments, [file])
        }
    }

    func testADeletedChatDoesNotDonateItsDraftToTheNextChat() throws {
        try fixture { store, defaults in
            let old = try XCTUnwrap(store.activeID)
            store.draft = "Private to this chat"
            store.draftAttachments = [file]
            store.persistConversationsImmediately()
            store.delete(old)
            XCTAssertEqual(store.draft, "")
            XCTAssertTrue(store.draftAttachments.isEmpty)
            XCTAssertNil(defaults.data(forKey: ComposerDraftArchive.key(old)))
        }
    }

    func testOpeningAnUnknownChatDoesNotDiscardTheCurrentDraft() throws {
        try fixture { store, _ in
            let id = store.activeID
            store.draft = "Unsent"
            store.openChat("missing")
            XCTAssertEqual(store.activeID, id)
            XCTAssertEqual(store.draft, "Unsent")
        }
    }

    func testCancellingAnEditRestoresTheUnsentWork() throws {
        try fixture { store, _ in
            let id = try XCTUnwrap(store.activeID)
            let index = try XCTUnwrap(store.conversations.firstIndex { $0.id == id })
            let message = Message(id: "sent", role: .user, content: "Original message", createdAt: Date())
            store.conversations[index].messages = [message]
            store.draft = "My next message"
            store.draftAttachments = [file]
            store.beginEditing(message)
            XCTAssertEqual(store.draft, "Original message")
            XCTAssertTrue(store.draftAttachments.isEmpty)
            store.cancelEditing()
            XCTAssertEqual(store.draft, "My next message")
            XCTAssertEqual(store.draftAttachments, [file])
        }
    }

    func testALatePhotoImportStaysWithItsOriginalConversation() throws {
        try fixture { store, _ in
            let old = try XCTUnwrap(store.activeID)
            store.newChat()
            store.draft = "A different task"
            store.appendDraftAttachments([file], to: old)
            XCTAssertTrue(store.draftAttachments.isEmpty)
            XCTAssertEqual(store.draft, "A different task")
            store.openChat(old)
            XCTAssertEqual(store.draftAttachments, [file])
        }
    }

    func testFailedQuestionAnswerReturnsToItsOwnChatWithoutOverwritingNewText() throws {
        try fixture { store, _ in
            let old = try XCTUnwrap(store.activeID)
            store.newChat()
            store.restoreUnsentText("My answer", to: old)
            XCTAssertEqual(store.draft, "")
            store.openChat(old)
            XCTAssertEqual(store.draft, "My answer")
            store.draft = "Changed my mind"
            store.restoreUnsentText("Old answer", to: old)
            XCTAssertEqual(store.draft, "Changed my mind")
        }
    }

    func testUnreadableDraftIsPreservedInsteadOfOverwritten() throws {
        try fixture { _, defaults in
            let key = ComposerDraftArchive.key("broken")
            let bytes = Data("broken-json".utf8)
            defaults.set(bytes, forKey: key)
            let archive = ComposerDraftArchive(storage: defaults)
            XCTAssertThrowsError(try archive.load("broken"))
            XCTAssertThrowsError(try archive.save(ComposerDraft(text: "Replacement"), for: "broken"))
            XCTAssertEqual(defaults.data(forKey: key), bytes)
        }
    }

    func testTypingDoesNotRewriteAttachmentBytes() throws {
        let storage = DraftCountingStorage()
        let archive = ComposerDraftArchive(storage: storage)
        try archive.save(ComposerDraft(text: "One", attachments: [file]), for: "chat")
        try archive.save(ComposerDraft(text: "One more word", attachments: [file]), for: "chat")
        // Attachments live in their own file (named after their bytes): written once, not per keystroke.
        let attachmentWrites = storage.writes.filter { $0.key.contains(".attachments") }.values.reduce(0, +)
        XCTAssertEqual(attachmentWrites, 1)
        let reopened = ComposerDraftArchive(storage: storage)
        XCTAssertEqual(try reopened.load("chat").attachments, [file])
        XCTAssertEqual(try reopened.load("chat").text, "One more word")
    }

    func testAStorageFailureIsNotReportedAsASavedDraft() {
        let storage = DraftCountingStorage()
        storage.rejectWrites = true
        XCTAssertThrowsError(try ComposerDraftArchive(storage: storage).save(ComposerDraft(text: "Keep me"), for: "chat"))
    }

    // MARK: Read failures and interrupted saves (phase 1 regressions)

    /// A read that fails is not "no draft": before this, `load` swallowed the
    /// I/O error, returned an empty draft, and the next keystroke saved that
    /// empty draft over the original.
    func testAFailedReadIsNotAnEmptyDraftAndTheOriginalSurvives() throws {
        let storage = FaultyDraftStorage()
        try ComposerDraftArchive(storage: storage).save(ComposerDraft(text: "Original", attachments: [file]), for: "chat")
        let before = storage.values

        storage.failAllReads = true
        let archive = ComposerDraftArchive(storage: storage)
        XCTAssertThrowsError(try archive.load("chat"))
        XCTAssertThrowsError(try archive.save(ComposerDraft(text: ""), for: "chat"))
        XCTAssertEqual(storage.values, before)

        storage.failAllReads = false
        let recovered = try archive.load("chat")
        XCTAssertEqual(recovered.text, "Original")
        XCTAssertEqual(recovered.attachments, [file])
    }

    /// Text and attachments are two writes. When the second one failed, a
    /// relaunch used to show the new attachment with the old words.
    func testAnInterruptedSaveNeverMixesTextAndAttachmentsFromDifferentSaves() throws {
        let storage = FaultyDraftStorage()
        let other = Attachment(id: "file-2", name: "B.pdf", mime: "application/pdf", kind: .file, data: Data("B".utf8))
        let archive = ComposerDraftArchive(storage: storage)
        try archive.save(ComposerDraft(text: "A", attachments: [file]), for: "chat")

        storage.rejectWrite = { $0 == ComposerDraftArchive.key("chat") }
        XCTAssertThrowsError(try archive.save(ComposerDraft(text: "B", attachments: [other]), for: "chat"))
        storage.rejectWrite = { _ in false }

        let reopened = try ComposerDraftArchive(storage: storage).load("chat")
        XCTAssertEqual(reopened.text, "A")
        XCTAssertEqual(reopened.attachments, [file])
        // The unreferenced attachment file of the failed save is not left behind.
        let attachmentFiles = storage.values.keys.filter { $0.contains(".attachments") }
        XCTAssertEqual(attachmentFiles.count, 1)
    }

    func testReplacingAttachmentsRemovesTheOldFileOnlyAfterTheNewDraftIsSaved() throws {
        let storage = FaultyDraftStorage()
        let other = Attachment(id: "file-2", name: "B.pdf", mime: "application/pdf", kind: .file, data: Data("B".utf8))
        let archive = ComposerDraftArchive(storage: storage)
        try archive.save(ComposerDraft(text: "A", attachments: [file]), for: "chat")
        try archive.save(ComposerDraft(text: "B", attachments: [other]), for: "chat")
        try archive.save(ComposerDraft(text: "C"), for: "chat")
        XCTAssertTrue(storage.values.keys.filter { $0.contains(".attachments") }.isEmpty)
        XCTAssertEqual(try ComposerDraftArchive(storage: storage).load("chat"), ComposerDraft(text: "C"))
    }

    /// Drafts saved by build 110 and earlier keep their files under
    /// `<key>.attachments`; they still open, and move on their next save.
    func testOldLayoutDraftsAreReadAndMovedToTheNewLayoutOnSave() throws {
        let storage = FaultyDraftStorage()
        let key = ComposerDraftArchive.key("chat")
        storage.values[key] = Data(#"{"text":"Old words","mentions":[]}"#.utf8)
        storage.values[ComposerDraftArchive.legacyAttachmentsKey("chat")] = try JSONEncoder().encode([file])

        let archive = ComposerDraftArchive(storage: storage)
        let old = try archive.load("chat")
        XCTAssertEqual(old.text, "Old words")
        XCTAssertEqual(old.attachments, [file])

        try archive.save(ComposerDraft(text: "Old words, more", attachments: [file]), for: "chat")
        XCTAssertNil(storage.values[ComposerDraftArchive.legacyAttachmentsKey("chat")])
        let reopened = try ComposerDraftArchive(storage: storage).load("chat")
        XCTAssertEqual(reopened.text, "Old words, more")
        XCTAssertEqual(reopened.attachments, [file])
    }

    func testMergingKeepsTheSavedDraftAndWhatWasTypedMeanwhile() {
        let other = Attachment(id: "file-2", name: "B.pdf", mime: "application/pdf", kind: .file, data: Data("B".utf8))
        let stored = ComposerDraft(text: "Saved", mentions: [], attachments: [file])
        let typed = ComposerDraft(
            text: "Forge, new", mentions: [DraftMention(display: "Forge", slug: "forja", location: 0)],
            attachments: [file, other]
        )
        let merged = ComposerDraft.merging(stored: stored, typed: typed)
        XCTAssertEqual(merged.text, "Saved\n\nForge, new")
        XCTAssertEqual(merged.mentions.first?.location, 7)
        XCTAssertNotNil(merged.mentions.first?.range(in: merged.text))
        XCTAssertEqual(merged.attachments, [file, other])
        XCTAssertEqual(ComposerDraft.merging(stored: stored, typed: ComposerDraft()), stored)
        XCTAssertEqual(ComposerDraft.merging(stored: ComposerDraft(), typed: typed), typed)
    }

    /// The whole path in the app: launch while the draft cannot be read (the
    /// phone still locked, say), type, come back, and find both.
    func testTypingWhileTheSavedDraftIsUnreadableKeepsBothWhenItBecomesReadable() throws {
        let suite = "alice.drafts-test.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let storage = FaultyDraftStorage()

        let first = AppStore(defaults: defaults, conversationStorage: storage)
        let id = try XCTUnwrap(first.activeID)
        first.draft = "Original"
        first.draftAttachments = [file]
        first.persistConversationsImmediately()
        let saved = storage.values[ComposerDraftArchive.key(id)]

        storage.failReads = { $0.hasPrefix(ComposerDraftArchive.key(id)) }
        let locked = AppStore(defaults: defaults, conversationStorage: storage)
        locked.openChat(id)
        XCTAssertEqual(locked.draft, "")
        XCTAssertNotNil(locked.storageWarning)
        locked.draft = "Typed meanwhile"
        locked.persistConversationsImmediately()
        XCTAssertEqual(storage.values[ComposerDraftArchive.key(id)], saved, "nothing written over the original")

        storage.failReads = { _ in false }
        locked.retryUnreadableDrafts()
        XCTAssertEqual(locked.draft, "Original\n\nTyped meanwhile")
        XCTAssertEqual(locked.draftAttachments, [file])
        XCTAssertNil(locked.storageWarning)

        let reopened = AppStore(defaults: defaults, conversationStorage: storage)
        reopened.openChat(id)
        XCTAssertEqual(reopened.draft, "Original\n\nTyped meanwhile")
        XCTAssertEqual(reopened.draftAttachments, [file])
    }

    func testLegacyTextDraftMigratesAndDoesNotReturnAfterBeingCleared() throws {
        try fixture { store, defaults in
            let id = try XCTUnwrap(store.activeID)
            store.persistConversationsImmediately()
            defaults.removeObject(forKey: ComposerDraftArchive.key(id))
            defaults.set([id: "Old draft"], forKey: "alice.chat.unsentDrafts")
            let migrated = AppStore(defaults: defaults)
            migrated.openChat(id)
            XCTAssertEqual(migrated.draft, "Old draft")
            migrated.draft = ""
            migrated.persistConversationsImmediately()
            let reopened = AppStore(defaults: defaults)
            reopened.openChat(id)
            XCTAssertEqual(reopened.draft, "")
        }
    }

    func testRecentsAttentionUsesLiveMessagesEvenWhenShelfMembershipIsUnchanged() throws {
        try fixture { store, _ in
            let snapshot = try XCTUnwrap(store.recentConversations.first)
            let index = try XCTUnwrap(store.conversations.firstIndex { $0.id == snapshot.id })
            let approval = Message.Approval(runID: "run", title: "Approve", detail: nil, command: nil, choices: [.once])
            store.conversations[index].messages = [Message(
                id: "reply", role: .assistant, content: "", createdAt: Date(), approval: approval
            )]
            XCTAssertEqual(store.attention(for: snapshot), .needsYou)
            store.conversations[index].messages[0].approval = nil
            XCTAssertNil(store.attention(for: snapshot))
        }
    }
}

private final class DraftCountingStorage: ConversationStorage {
    var values: [String: Data] = [:]
    var writes: [String: Int] = [:]
    var rejectWrites = false
    func data(forKey key: String) -> Data? { values[key] }
    func set(_ value: Any?, forKey key: String) {
        guard !rejectWrites else { return }
        values[key] = value as? Data
        writes[key, default: 0] += 1
    }
    func removeObject(forKey key: String) { values[key] = nil }
}

/// Storage whose reads can fail with an I/O error and whose writes can be
/// refused per key, as a full disk or an interrupted write would.
private final class FaultyDraftStorage: ConversationStorage {
    var values: [String: Data] = [:]
    var failReads: (String) -> Bool = { _ in false }
    var rejectWrite: (String) -> Bool = { _ in false }

    func data(forKey key: String) -> Data? { try? readData(forKey: key) }
    func readData(forKey key: String) throws -> Data? {
        if failReads(key) { throw CocoaError(.fileReadNoPermission) }
        return values[key]
    }
    func set(_ value: Any?, forKey key: String) {
        guard !rejectWrite(key) else { return }
        values[key] = value as? Data
    }
    func removeObject(forKey key: String) { values[key] = nil }
}

private extension FaultyDraftStorage {
    /// All reads fail, or none.
    var failAllReads: Bool {
        get { failReads("") }
        set { failReads = { _ in newValue } }
    }
}
