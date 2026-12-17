import SwiftUI

/// The top of Alice's empty home: her orb, a greeting for the time of day,
/// the date, and — only when there is something — a short list of what
/// happened meanwhile. With nothing new it stays a greeting and a field.
struct HomeGreeting: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    var compact = false

    var body: some View {
        let digest = store.newsDigest
        VStack(spacing: Space.s) {
            // At accessibility sizes the words need the room more than the orb.
            if !compact, !typeSize.isAccessibilitySize {
                AlicePresenceOrb(state: store.presenceState(digest), size: 64)
                    .padding(.bottom, Space.s)
            }
            TimelineView(.everyMinute) { context in
                VStack(spacing: Space.xs) {
                    Text(Self.greeting(at: context.date))
                        .font(.aliceTitle(.largeTitle))
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("home.title")
                    Text(Agenda.dayTitle(context.date))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            }
            if digest.isEmpty || compact {
                Text("Everything is in order. Ask Alice for anything.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.xs)
                    .accessibilityIdentifier("home.subtitle")
            } else {
                HomeBrief(digest: digest)
                    .padding(.top, Space.m)
            }
        }
        .padding(.horizontal, Space.xl)
        // Beyond this the block grew taller than the room between the header
        // and the composer and ran under the header.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// "Good morning" until 13:00, "Good afternoon" until 20:00, then "Good evening".
    static func greeting(at date: Date, calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: date) {
        case 6..<13: String(localized: "Good morning")
        case 13..<20: String(localized: "Good afternoon")
        default: String(localized: "Good evening")
        }
    }
}

/// "Meanwhile": up to three items, decisions first, each opening where it lives.
private struct HomeBrief: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let digest: NewsDigest

    var body: some View {
        let items = Array((digest.decisions + digest.finished + digest.reviews).prefix(3))
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Meanwhile")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .tracking(0.6)
                .foregroundStyle(.secondary)
            ForEach(items) { item in
                Button { store.open(item) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                        Circle().fill(NewsDot.colour(item.kind, scheme)).frame(width: 7, height: 7)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title).font(.subheadline).foregroundStyle(.primary).lineLimit(2)
                            Text(item.source).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if digest.count > items.count {
                Text("And \(digest.count - items.count) more in What's new")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(Space.l)
        .frame(maxWidth: 420, alignment: .leading)
        .background(Palette.card(scheme), in: .rect(cornerRadius: Radius.m, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.m, style: .continuous).stroke(Palette.hairline(scheme))
        }
        .accessibilityIdentifier("home.brief")
    }
}
