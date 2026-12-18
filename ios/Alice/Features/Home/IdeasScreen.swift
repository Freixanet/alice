import SwiftUI

/// Things Alice offers to do, in one place: what she proposed from the feed
/// ("Do it") and routines she can set up. A first version to find out whether
/// ideas are useful at all (plan, phase 2b) before giving them a backend of
/// their own.
struct IdeasScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    /// Back to the chat, where the idea continues.
    let onOpenedChat: () -> Void

    private var offers: [FeedPost] {
        store.feed.posts.filter { !$0.deleted && !($0.offer?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
    }

    var body: some View {
        List {
            if !offers.isEmpty {
                Section("For you") {
                    ForEach(offers) { post in
                        Button {
                            store.takeOffer(post)
                            onOpenedChat()
                        } label: {
                            row(symbol: "sparkles", title: post.offer ?? "", detail: post.headline)
                        }
                        .accessibilityIdentifier("ideas.offer.\(post.id)")
                    }
                }
            }
            Section {
                ForEach(RoutineBrief.templates) { template in
                    Button {
                        store.openToday()
                        store.draft = String(localized: "Set up a routine: \(template.name). \(template.prompt)")
                        onOpenedChat()
                    } label: {
                        row(symbol: template.symbol, title: template.title, detail: template.prompt)
                    }
                    .accessibilityIdentifier("ideas.routine.\(template.id)")
                }
            } header: {
                Text("Routines I can set up")
            } footer: {
                Text("Opens it in Alice's chat for you to adjust before sending.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Palette.background(scheme))
        .navigationTitle("Ideas")
        .accessibilityIdentifier("ideas.screen")
    }

    private func row(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: Space.m) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Palette.presence[0])
                .frame(width: 28)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
            }
        }
        .padding(.vertical, Space.xs)
        .contentShape(.rect)
    }
}
