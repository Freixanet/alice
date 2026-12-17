import XCTest
@testable import Alice

@MainActor
final class NewsDigestTests: XCTestCase {
    func testActiveChatIsLeftOut() {
        let digest = NewsDigest.build(
            chats: [
                .init(id: "a", name: "Alice", approvals: [("r1", "Pay invoice")], unseenReply: true),
                .init(id: "b", name: "Coder", unseenReply: true),
            ],
            activeID: "a", health: [], offline: false
        )
        XCTAssertTrue(digest.decisions.isEmpty)
        XCTAssertEqual(digest.finished.map(\.conversationID), ["b"])
    }

    func testTheSameRequestIsCountedOnce() {
        let digest = NewsDigest.build(
            chats: [
                .init(id: "a", name: "Alice", approvals: [("r1", "Delete files"), ("r2", "Send mail")]),
                .init(id: "b", name: "Coder", approvals: [("r1", "Delete files")]),
            ],
            activeID: nil, health: [("gateway", "Gateway"), ("gateway", "Gateway")], offline: false
        )
        XCTAssertEqual(digest.decisions.map(\.id), ["approval:r1", "approval:r2"])
        XCTAssertEqual(digest.reviews.count, 1)
        XCTAssertNil(digest.reviews.first?.conversationID)
        XCTAssertEqual(digest.count, 3)
    }

    func testQuestionsAreDecisionsToo() {
        let digest = NewsDigest.build(
            chats: [.init(id: "a", name: "Alice", questions: [("q1", "Which day?")])],
            activeID: nil, health: [], offline: true
        )
        XCTAssertEqual(digest.decisions.first?.id, "question:q1")
        XCTAssertTrue(digest.offline)
    }

    func testSummaryFollowsTheOrderOfUrgency() {
        let digest = NewsDigest.build(
            chats: [
                .init(id: "a", name: "A", approvals: [("r1", "x"), ("r2", "y")], unseenReply: true),
            ],
            activeID: nil, health: [("h", "Disk")], offline: false
        )
        XCTAssertEqual(digest.summary.map(\.kind), [.decision, .finished, .review])
        XCTAssertTrue(digest.summary[0].text.contains("2"))
    }

    func testNothingNewIsEmpty() {
        let digest = NewsDigest.build(chats: [.init(id: "a", name: "A")], activeID: nil, health: [], offline: false)
        XCTAssertTrue(digest.isEmpty)
        XCTAssertTrue(digest.summary.isEmpty)
    }

    func testGreetingFollowsTheHour() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func at(_ hour: Int) -> String {
            let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: hour))!
            return HomeGreeting.greeting(at: date, calendar: calendar)
        }
        XCTAssertEqual(at(8), at(12))
        XCTAssertEqual(at(14), at(19))
        XCTAssertEqual(at(21), at(3))
        XCTAssertNotEqual(at(8), at(14))
        XCTAssertNotEqual(at(14), at(21))
    }
}
