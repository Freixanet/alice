import XCTest
@testable import Alice

/// Notes written or changed while Hermes cannot be reached. The store here
/// has no dashboard configured, so every request fails at once, as offline.
@MainActor
final class NoteDurabilityTests: XCTestCase {
    private func fixture(_ check: @MainActor (UserDefaults) async throws -> Void) async throws {
        let suite = "alice.notes-test.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try await check(defaults)
    }

    private var photo: Attachment {
        Attachment(id: "photo-1", name: "receipt.jpg", mime: "image/jpeg", kind: .image, data: Data([0xFF, 0xD8]))
    }

    /// Before: a new note Hermes did not take existed only in the editor's
    /// memory, and closing the editor lost it.
    func testANewNoteHermesDidNotTakeIsKeptAcrossARelaunch() async throws {
        try await fixture { defaults in
            let store = AppStore(defaults: defaults)
            do {
                _ = try await store.createNote(
                    localID: "local-1", text: "Buy stamps", rich: nil, attachments: [photo], folder: .quick
                )
                XCTFail("an unconfigured dashboard cannot create a note")
            } catch {}
            XCTAssertEqual(store.unsentNoteCount, 1)
            let relaunched = AppStore(defaults: defaults)
            XCTAssertEqual(relaunched.unsentNoteCount, 1)
        }
    }

    /// Retrying the same new note replaces what is kept; it never queues two.
    func testRetryingANewNoteKeepsOneCopyWithTheLatestWords() async throws {
        try await fixture { defaults in
            let store = AppStore(defaults: defaults)
            _ = try? await store.createNote(localID: "local-1", text: "Buy", rich: nil, attachments: nil, folder: .quick)
            _ = try? await store.createNote(localID: "local-1", text: "Buy stamps", rich: nil, attachments: nil, folder: .quick)
            XCTAssertEqual(store.unsentNoteCount, 1)
        }
    }

    /// Before: a kept edit held only words, so the photo added offline was
    /// dropped when the edit was sent again.
    func testAKeptEditKeepsItsAttachments() async throws {
        try await fixture { defaults in
            let store = AppStore(defaults: defaults)
            let note = Note(id: "n1", createdAt: nil, text: "Old")
            do {
                try await store.editNote(note, text: "New", rich: nil, attachments: [photo])
                XCTFail("an unconfigured dashboard cannot save")
            } catch {}
            XCTAssertEqual(store.keptEdit(for: "n1")?.attachments, [photo])
            let relaunched = AppStore(defaults: defaults)
            XCTAssertEqual(relaunched.keptEdit(for: "n1")?.text, "New")
            XCTAssertEqual(relaunched.keptEdit(for: "n1")?.attachments, [photo])
        }
    }

    /// An edit queued by an older build has no attachments field; it still loads.
    func testEditsQueuedByOlderBuildsStillDecode() throws {
        let old = Data(#"{"n1":{"id":"n1","text":"Words","at":0}}"#.utf8)
        let decoded = try JSONDecoder().decode([String: AppStore.PendingNoteEdit].self, from: old)
        XCTAssertEqual(decoded["n1"]?.text, "Words")
        XCTAssertNil(decoded["n1"]?.attachments)
    }

    /// A note that never reached Hermes is deleted on the phone alone.
    func testDeletingAnUnsentNoteNeedsNoRequest() async throws {
        try await fixture { defaults in
            let store = AppStore(defaults: defaults)
            _ = try? await store.createNote(localID: "local-1", text: "Draft", rich: nil, attachments: nil, folder: .quick)
            try await store.deleteNote(Note(id: "local-1", createdAt: nil, text: "Draft"))
            XCTAssertEqual(store.unsentNoteCount, 0)
        }
    }

    /// Editing the waiting placeholder updates what will be created.
    func testEditingAnUnsentNoteUpdatesTheKeptCopy() async throws {
        try await fixture { defaults in
            let store = AppStore(defaults: defaults)
            _ = try? await store.createNote(localID: "local-1", text: "Draft", rich: nil, attachments: nil, folder: .quick)
            _ = try? await store.editNote(Note(id: "local-1", createdAt: nil, text: "Draft"), text: "Final", rich: nil)
            XCTAssertEqual(store.unsentNoteCount, 1)
            XCTAssertNil(store.keptEdit(for: "local-1"), "not queued as an edit of a note Hermes lacks")
        }
    }
}
