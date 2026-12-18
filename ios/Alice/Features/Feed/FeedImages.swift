import SwiftUI
import UIKit

/// The picture that goes with a post: the one the publisher chose for the
/// first of its sources (`og:image`), found by reading that page's head. Kept
/// on this phone only; a post with no usable picture simply has none.
///
/// Reading a source's page from the phone shows that publisher this phone's
/// address, which opening the citation would also do. Only https pages are
/// read, only the first 200 KB of each, and only once per source: the answer,
/// including "none", is remembered.
actor FeedImages {
    static let shared = FeedImages()

    private static let key = "alice.feed.imageURLs"
    private var found: [String: String]
    private var inFlight: [String: Task<URL?, Never>] = [:]
    private let cache = NSCache<NSString, UIImage>()

    init(defaults: UserDefaults = .standard) {
        found = (defaults.dictionary(forKey: Self.key) as? [String: String]) ?? [:]
    }

    /// The picture for a source page, or nil.
    func imageURL(forSource source: URL) async -> URL? {
        guard source.scheme == "https" else { return nil }
        let key = source.absoluteString
        if let known = found[key] { return known.isEmpty ? nil : URL(string: known) }
        if let running = inFlight[key] { return await running.value }
        let task = Task { await Self.read(source) }
        inFlight[key] = task
        let url = await task.value
        inFlight[key] = nil
        remember(key, url)
        return url
    }

    func image(at url: URL) async -> UIImage? {
        if let hit = cache.object(forKey: url.absoluteString as NSString) { return hit }
        guard url.scheme == "https",
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count < 8_000_000,
              let image = UIImage(data: data)
        else { return nil }
        cache.setObject(image, forKey: url.absoluteString as NSString)
        return image
    }

    private func remember(_ key: String, _ url: URL?) {
        found[key] = url?.absoluteString ?? ""
        // Bounded: the oldest answers are not worth the space.
        if found.count > 400 { found = Dictionary(uniqueKeysWithValues: found.suffix(300).map { ($0.key, $0.value) }) }
        UserDefaults.standard.set(found, forKey: Self.key)
    }

    private static func read(_ page: URL) async -> URL? {
        var request = URLRequest(url: page, timeoutInterval: 6)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        request.setValue("bytes=0-200000", forHTTPHeaderField: "Range")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let html = String(data: data.prefix(200_000), encoding: .utf8)
                ?? String(data: data.prefix(200_000), encoding: .isoLatin1)
        else { return nil }
        return pictureURL(inHead: html, base: response.url ?? page)
    }

    /// `og:image`, then `twitter:image`, from the page's meta tags.
    nonisolated static func pictureURL(inHead html: String, base: URL) -> URL? {
        let head = html.range(of: "</head>", options: .caseInsensitive).map { String(html[..<$0.lowerBound]) } ?? html
        guard let tags = try? NSRegularExpression(pattern: "<meta\\s[^>]*>", options: .caseInsensitive) else { return nil }
        func attribute(_ name: String, in tag: String) -> String? {
            guard let regex = try? NSRegularExpression(
                pattern: "\\b\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')", options: .caseInsensitive
            ), let match = regex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag))
            else { return nil }
            for group in 1...2 {
                if let range = Range(match.range(at: group), in: tag) { return String(tag[range]) }
            }
            return nil
        }
        var byName: [String: String] = [:]
        for match in tags.matches(in: head, range: NSRange(head.startIndex..., in: head)) {
            guard let range = Range(match.range, in: head) else { continue }
            let tag = String(head[range])
            let name = (attribute("property", in: tag) ?? attribute("name", in: tag))?.lowercased()
            if let name, let content = attribute("content", in: tag), !content.isEmpty, byName[name] == nil {
                byName[name] = content.replacingOccurrences(of: "&amp;", with: "&")
            }
        }
        for name in ["og:image:secure_url", "og:image", "twitter:image", "twitter:image:src"] {
            if let value = byName[name], let url = URL(string: value, relativeTo: base)?.absoluteURL,
               url.scheme == "https" { return url }
        }
        return nil
    }
}

/// The post's picture under its text; nothing at all until there is one, so a
/// post without a picture is not left with a grey box.
struct FeedPostImage: View {
    let post: FeedPost
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .clipShape(.rect(cornerRadius: 16))
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: image == nil)
        .task(id: post.id) {
            guard image == nil, let source = post.sourceLinks.first?.url else { return }
            guard let url = await FeedImages.shared.imageURL(forSource: source) else { return }
            image = await FeedImages.shared.image(at: url)
        }
    }
}

/// A large mark for the post's subject, as a tile before its title: an emoji
/// picked from the category and kicker, so every post has something to look at.
enum FeedMark {
    static func emoji(for post: FeedPost) -> String {
        let text = "\(post.category) \(post.kicker) \(post.headline)".lowercased()
        let table: [([String], String)] = [
            (["vuelo", "flight", "viaje", "travel", "hotel"], "✈️"),
            (["pension", "pensión", "boe", "ley", "law", "decree", "decreto", "vote", "votación"], "🏛️"),
            (["codex", "code", "developer", "github", "api", "agent", "ai ", "ia ", "llm", "model"], "🧑‍💻"),
            (["job", "empleo", "application", "candidatura", "career", "cv"], "💼"),
            (["price", "precio", "deal", "chollo", "offer", "oferta", "subscription", "suscrip", "€", "$"], "🏷️"),
            (["money", "finance", "bank", "banco", "debt", "tax", "impuesto", "invest"], "💰"),
            (["health", "salud", "vaccine", "vacuna", "fitness", "peso", "dog", "perro", "rabies"], "💉"),
            (["car", "coche", "auto", "subasta"], "🚗"),
            (["phone", "iphone", "app", "instagram", "meta", "google", "apple"], "📱"),
            (["learn", "aprend", "study", "estudi", "course", "curso"], "🎓"),
            (["news", "noticia", "world", "mundo", "politic"], "📰"),
        ]
        return table.first { entry in entry.0.contains { text.contains($0) } }?.1 ?? "✨"
    }
}
