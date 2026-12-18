import XCTest
@testable import Alice

final class FeedImagesTests: XCTestCase {
    private let base = URL(string: "https://example.com/a/b")!

    func testReadsOpenGraphImage() {
        let html = #"<html><head><meta property="og:title" content="x"><meta property="og:image" content="https://cdn.example.com/p.jpg"></head><body></body></html>"#
        XCTAssertEqual(FeedImages.pictureURL(inHead: html, base: base)?.absoluteString, "https://cdn.example.com/p.jpg")
    }

    func testContentBeforePropertyAndRelativeURL() {
        let html = #"<head><meta content='/img/hero.png?a=1&amp;b=2' property='og:image'></head>"#
        XCTAssertEqual(FeedImages.pictureURL(inHead: html, base: base)?.absoluteString, "https://example.com/img/hero.png?a=1&b=2")
    }

    func testFallsBackToTwitterImageAndPrefersOpenGraph() {
        let both = #"<head><meta name="twitter:image" content="https://t.example/t.jpg"><meta property="og:image" content="https://o.example/o.jpg"></head>"#
        XCTAssertEqual(FeedImages.pictureURL(inHead: both, base: base)?.host, "o.example")
        let twitter = #"<head><meta name="twitter:image" content="https://t.example/t.jpg"></head>"#
        XCTAssertEqual(FeedImages.pictureURL(inHead: twitter, base: base)?.host, "t.example")
    }

    func testIgnoresInsecureAndMissingImages() {
        XCTAssertNil(FeedImages.pictureURL(inHead: #"<head><meta property="og:image" content="http://x.example/a.jpg"></head>"#, base: base))
        XCTAssertNil(FeedImages.pictureURL(inHead: "<head><title>t</title></head>", base: base))
    }

    func testOnlyTheHeadIsRead() {
        let html = #"<head></head><body><meta property="og:image" content="https://late.example/a.jpg"></body>"#
        XCTAssertNil(FeedImages.pictureURL(inHead: html, base: base))
    }

    func testMarkFollowsTheSubject() {
        func post(_ headline: String, category: String = "") -> FeedPost {
            FeedPost(id: "1", kicker: "", category: category, headline: headline, body: "", sourceLinks: [], createdAt: Date())
        }
        XCTAssertEqual(FeedMark.emoji(for: post("Rabies vaccination is not mandatory")), "💉")
        XCTAssertEqual(FeedMark.emoji(for: post("Track BOE pension-rise vote")), "🏛️")
        XCTAssertEqual(FeedMark.emoji(for: post("Something unrelated")), "✨")
    }
}
