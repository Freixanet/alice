import SwiftUI

/// The compact notice under the header of a chat: "2 decisions · 1 reply".
/// It lives in the header's own space (not hanging below it, where taps fell
/// through to the chat), and the reader's typing keeps its focus. Tapping it
/// opens `NewsSheet`; with nothing new it is not there at all.
struct NewsNotice: View {
    let digest: NewsDigest
    let onOpen: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if !digest.isEmpty {
            Button(action: onOpen) {
                HStack(spacing: Space.s) {
                    ForEach(Array(digest.summary.enumerated()), id: \.offset) { index, part in
                        if index > 0 {
                            Text(verbatim: "·").foregroundStyle(.tertiary)
                        }
                        HStack(spacing: Space.xs + 1) {
                            Circle().fill(NewsDot.colour(part.kind, scheme)).frame(width: 7, height: 7)
                            Text(part.text)
                        }
                    }
                    if digest.offline {
                        Image(systemName: "wifi.slash")
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Offline")
                    }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, Space.m)
                .padding(.vertical, Space.s)
                .frame(minHeight: 36)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .accessibilityHint("Shows what is new")
            .accessibilityIdentifier("chat.news")
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

enum NewsDot {
    static func colour(_ kind: NewsDigest.Item.Kind, _ scheme: ColorScheme) -> Color {
        switch kind {
        case .decision: Palette.attention(scheme)
        case .finished: Palette.success(scheme)
        case .review: Palette.warning(scheme)
        }
    }
}

/// What the notice stands for, grouped: decisions first, then what finished,
/// then what needs a look. Each row opens its chat (or Activity). Offline, it
/// says the states may be out of date; it never offers to approve here.
struct NewsSheet: View {
    let digest: NewsDigest
    let onOpen: (NewsDigest.Item) -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if digest.offline {
                    Section {
                        Label {
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                Text("No connection to Hermes").font(.subheadline.weight(.semibold))
                                Text("These may be out of date. They are checked again before anything is approved.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "wifi.slash").foregroundStyle(Palette.warning(scheme))
                        }
                    }
                }
                group("Needs your decision", digest.decisions)
                group("Finished", digest.finished)
                group("To review", digest.reviews)
                if digest.isEmpty {
                    Text("Nothing new.").foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.card(scheme))
            .navigationTitle("What's new")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func group(_ title: LocalizedStringKey, _ items: [NewsDigest.Item]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { item in
                    Button {
                        dismiss()
                        onOpen(item)
                    } label: {
                        HStack(spacing: Space.m) {
                            Circle().fill(NewsDot.colour(item.kind, scheme)).frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                Text(item.title).foregroundStyle(.primary).lineLimit(2)
                                Text(item.source).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: Space.s)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("news.item.\(item.id)")
                }
            }
            .listRowBackground(Palette.background(scheme))
        }
    }
}
