import XCTest
@testable import Alice

@MainActor
final class ReadingPositionTests: XCTestCase {
    private func fixture(_ check: (UserDefaults) throws -> Void) throws {
        let suite = "alice.reading-test.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try check(defaults)
    }

    private let ids = (0..<40).map { "m\($0)" }

    func testASavedPointSurvivesReopeningTheApp() throws {
        try fixture { defaults in
            let positions = ReadingPositions(defaults: defaults)
            positions.save("chat", anchorID: "m30", windowStartID: "m25")
            let reopened = ReadingPositions(defaults: defaults)
            XCTAssertEqual(
                reopened.restorePoint(for: "chat", messageIDs: ids, defaultWindowStart: 25),
                ReadingPositions.RestorePoint(anchorID: "m30", windowStart: 25)
            )
        }
    }

    func testAChatWithNoPointOpensAtTheEnd() throws {
        try fixture { defaults in
            let positions = ReadingPositions(defaults: defaults)
            XCTAssertNil(positions.restorePoint(for: "chat", messageIDs: ids, defaultWindowStart: 25))
        }
    }

    func testReachingTheEndClearsThePoint() throws {
        try fixture { defaults in
            let positions = ReadingPositions(defaults: defaults)
            positions.save("chat", anchorID: "m30", windowStartID: nil)
            positions.save("chat", anchorID: nil, windowStartID: nil)
            XCTAssertNil(positions.restorePoint(for: "chat", messageIDs: ids, defaultWindowStart: 25))
            XCTAssertNil(ReadingPositions(defaults: defaults).entries["chat"])

            positions.save("other", anchorID: "m10", windowStartID: nil)
            positions.clear("other")
            XCTAssertNil(ReadingPositions(defaults: defaults).entries["other"])
        }
    }

    func testAMessageThatIsGoneFallsBackToTheEnd() throws {
        try fixture { defaults in
            let positions = ReadingPositions(defaults: defaults)
            positions.save("chat", anchorID: "deleted", windowStartID: "m2")
            XCTAssertNil(positions.restorePoint(for: "chat", messageIDs: ids, defaultWindowStart: 25))
            // Not forgotten: the transcript may simply not have loaded yet.
            XCTAssertNotNil(positions.entries["chat"])
        }
    }

    func testAPointBeforeTheLatestPageLaysOutFromWhereTheReaderHadIt() throws {
        try fixture { defaults in
            let positions = ReadingPositions(defaults: defaults)
            // Reached through "Show earlier messages".
            positions.save("chat", anchorID: "m12", windowStartID: "m8")
            XCTAssertEqual(
                positions.restorePoint(for: "chat", messageIDs: ids, defaultWindowStart: 25),
                ReadingPositions.RestorePoint(anchorID: "m12", windowStart: 8)
            )
            // The page start is gone: the anchor itself starts the window.
            positions.save("chat", anchorID: "m12", windowStartID: "gone")
            XCTAssertEqual(
                positions.restorePoint(for: "chat", messageIDs: ids, defaultWindowStart: 25),
                ReadingPositions.RestorePoint(anchorID: "m12", windowStart: 12)
            )
            // A saved start after the default never shrinks what is laid out.
            positions.save("chat", anchorID: "m35", windowStartID: "m33")
            XCTAssertEqual(
                positions.restorePoint(for: "chat", messageIDs: ids, defaultWindowStart: 25),
                ReadingPositions.RestorePoint(anchorID: "m35", windowStart: 25)
            )
        }
    }

    func testOnlyTheMostRecentConversationsAreKept() throws {
        try fixture { defaults in
            let positions = ReadingPositions(defaults: defaults)
            let start = Date(timeIntervalSince1970: 1_000_000)
            for index in 0..<(ReadingPositions.limit + 5) {
                positions.save("chat\(index)", anchorID: "m1", windowStartID: nil,
                               now: start.addingTimeInterval(TimeInterval(index)))
            }
            let reopened = ReadingPositions(defaults: defaults)
            XCTAssertEqual(reopened.entries.count, ReadingPositions.limit)
            for index in 0..<5 { XCTAssertNil(reopened.entries["chat\(index)"]) }
            XCTAssertNotNil(reopened.entries["chat\(ReadingPositions.limit + 4)"])
        }
    }

    func testRecordsWithMissingFieldsOrUnreadableEntriesStillRead() throws {
        try fixture { defaults in
            let stored = """
            {
              "old": { "messageID": "m3" },
              "broken": { "windowStartID": "m1" },
              "full": { "messageID": "m30", "windowStartID": "m20", "savedAt": 10, "future": true }
            }
            """
            defaults.set(Data(stored.utf8), forKey: ReadingPositions.defaultsKey)
            let positions = ReadingPositions(defaults: defaults)
            XCTAssertEqual(positions.entries["old"]?.messageID, "m3")
            XCTAssertNil(positions.entries["old"]?.windowStartID)
            XCTAssertNil(positions.entries["broken"])
            XCTAssertEqual(positions.entries["full"]?.windowStartID, "m20")
        }
    }

    func testUnreadablePreferencesOpenAtTheEnd() throws {
        try fixture { defaults in
            defaults.set(Data("not json".utf8), forKey: ReadingPositions.defaultsKey)
            let positions = ReadingPositions(defaults: defaults)
            XCTAssertTrue(positions.entries.isEmpty)
            XCTAssertNil(positions.restorePoint(for: "chat", messageIDs: ids, defaultWindowStart: 25))
        }
    }

    func testTheTopOfWhatIsVisibleFollowsTranscriptOrder() {
        XCTAssertEqual(ReadingPositions.topmost(visible: ["m7", "m5", "m6"], in: ids), "m5")
        XCTAssertNil(ReadingPositions.topmost(visible: [], in: ids))
        XCTAssertNil(ReadingPositions.topmost(visible: ["elsewhere"], in: ids))
    }

    func testTheStoreKeepsPositionsInItsOwnDefaults() throws {
        try fixture { defaults in
            let store = AppStore(defaults: defaults)
            store.readingPositions.save("chat", anchorID: "m4", windowStartID: nil)
            XCTAssertEqual(AppStore(defaults: defaults).readingPositions.entries["chat"]?.messageID, "m4")
        }
    }
}
