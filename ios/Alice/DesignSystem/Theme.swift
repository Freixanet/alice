import SwiftUI

/// The palette Alice uses on the web, ported so the two clients read as one
/// product: warm paper in light, near-black in dark, and an accent the user
/// picks that tints selection rather than shouting.
enum Accent: String, CaseIterable, Identifiable, Sendable {
    case stone, sage, sky, violet, rose, amber

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .stone: "Stone"
        case .sage: "Sage"
        case .sky: "Sky"
        case .violet: "Violet"
        case .rose: "Rose"
        case .amber: "Amber"
        }
    }

    /// The swatch shown in Settings, identical in both themes.
    var swatch: Color {
        switch self {
        case .stone: Color(hex: 0xD4D0C8)
        case .sage: Color(hex: 0x8FA894)
        case .sky: Color(hex: 0x7FA3BF)
        case .violet: Color(hex: 0xA392BE)
        case .rose: Color(hex: 0xC49293)
        case .amber: Color(hex: 0xC4A574)
        }
    }

    /// The chosen accent, resolved for a scheme.
    ///
    /// Read this rather than `Color.accentColor`, which resolves the asset
    /// catalogue's colour and ignores the environment's `.tint` entirely — the
    /// accent setting appeared to do nothing because every place that showed
    /// it was drawing the system blue instead.
    func primary(_ scheme: ColorScheme) -> Color {
        switch (self, scheme) {
        case (.stone, .dark): Color(hex: 0xECECEA)
        case (.stone, _): Color(hex: 0x1A1A18)
        case (.sage, .dark): Color(hex: 0x9AAF9C)
        case (.sage, _): Color(hex: 0x4F6D55)
        case (.sky, .dark): Color(hex: 0x7FA3BF)
        case (.sky, _): Color(hex: 0x3D6580)
        case (.violet, .dark): Color(hex: 0xA392BE)
        case (.violet, _): Color(hex: 0x65548A)
        case (.rose, .dark): Color(hex: 0xC49293)
        case (.rose, _): Color(hex: 0x8F5456)
        case (.amber, .dark): Color(hex: 0xC4A574)
        case (.amber, _): Color(hex: 0x8A6A38)
        }
    }

    /// The fill for a control with a white knob on it — a switch, chiefly.
    ///
    /// `primary` is tuned for text and glyphs, where the contrast that matters
    /// is against the background. A switch inverts that: iOS draws the knob
    /// white, so the *track* is the background and it has to stay dark enough
    /// for the knob to read against it. Stone's dark primary is 0xECECEA,
    /// which put a white knob on a near-white track and made the switch look
    /// broken rather than on. Only that one is moved; every other accent
    /// already sits mid-tone and is passed through unchanged.
    /// Text and glyphs drawn on a fill of `primary`: black on the dark theme's light accents, white
    /// on the light theme's dark ones. White everywhere measured 2.3–2.8:1 on the dark accents (and
    /// about 1.2:1 on Stone), below the 4.5:1 text needs.
    func onFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .black : .white
    }

    /// Text and glyphs drawn on a fill of `control`: Stone's dark control is a mid grey that white
    /// reads on; every other dark control is the light primary, which needs black.
    func onControl(_ scheme: ColorScheme) -> Color {
        self == .stone || scheme != .dark ? .white : .black
    }

    func control(_ scheme: ColorScheme) -> Color {
        switch (self, scheme) {
        case (.stone, .dark): Color(hex: 0x6C6C68)
        default: primary(scheme)
        }
    }
}

enum ThemeChoice: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Surface colours. Liquid Glass supplies its own material, so these are for
/// the page behind it and for the few solid surfaces that sit on top.
enum Palette {
    // Alpha identity (2026-12, "intermedia"): porcelain and ink in the light,
    // a faintly indigo night in the dark. Colour carries meaning — who an
    // agent is, what needs you — and the aura behind Alice's presence.

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x121019) : Color(hex: 0xF8F7F4)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x1B1924) : Color(hex: 0xFFFFFF)
    }

    /// What a link is set in, whatever the theme.
    ///
    /// Deliberately outside the accent. The accent is a preference, and one
    /// of them — Stone, the default — is #ECECEA in the dark, the same
    /// near-white the body is set in: links took it faithfully and became
    /// invisible. A link also has a colour people already know, and blue is
    /// the one word of that vocabulary everybody speaks.
    ///
    /// Not the system blue, which is louder than anything else on these
    /// screens. A step deeper in the light so it holds against off-white
    /// paper, a step lighter in the dark so it does not vibrate against
    /// near-black.
    static func link(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x7FA9F0) : Color(hex: 0x2C5FC4)
    }

    static func muted(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x24212F) : Color(hex: 0xF0EEE9)
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.16)
            : Color(hex: 0x1C1B20).opacity(0.16)
    }

    /// A hairline between rows and around quiet surfaces: lighter than
    /// `border`, which outlines things that can be typed into or tapped.
    static func hairline(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.09) : Color(hex: 0x1C1B20).opacity(0.08)
    }

    /// The soft fill behind the person's own messages.
    static func ownMessage(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x9C8DFF).opacity(0.16) : Color(hex: 0x5847D6).opacity(0.10)
    }

    /// Something waits on the person: a dot, a rule, a tint — never body text
    /// (use `danger` for words). Coral, so it is not mistaken for failure.
    static func attention(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xFF7A5C) : Color(hex: 0xE2553A)
    }

    /// The colours of Alice's presence and of the aura behind it.
    static let presence: [Color] = [
        Color(hex: 0x7C6BF0), Color(hex: 0xE79BC4), Color(hex: 0xF5C389), Color(hex: 0x7C6BF0),
    ]

    static func aura(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x8C6EFF).opacity(0.24) : Color(hex: 0x7C6BF0).opacity(0.20)
    }

    // MARK: State

    /// Colours that say how something is going, and nothing else: a save
    /// that landed, a routine that failed, a message waiting its turn. Each
    /// is used only for state, never for decoration, and each is a step
    /// quieter than the system's so it sits with the paper rather than on it.
    /// Both readings meet AA against `background` and `card`.

    /// Done, delivered, healthy.
    static func success(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x7CC49A) : Color(hex: 0x2E7D4F)
    }

    /// Waiting, retrying, needs a look but nothing is lost.
    static func warning(_ scheme: ColorScheme) -> Color {
        // 0x8A5F0C: 0x9A6B10 measured 4.22:1 on the paper background, under AA's 4.5.
        scheme == .dark ? Color(hex: 0xE0B25C) : Color(hex: 0x8A5F0C)
    }

    /// Failed, refused, or about to delete.
    static func danger(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0xE58C8C) : Color(hex: 0xB23A3A)
    }

    /// In progress, informational, neither a success nor a failure.
    static func info(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x8BB4D9) : Color(hex: 0x3D6580)
    }
}


extension Font {
    /// Alice's voice: New York, the system serif, for greetings, titles and
    /// the opening of her replies. It ships with iOS, scales with Dynamic Type
    /// at every size and has the weights Instrument Serif lacked.
    /// (Instrument Serif stays bundled for the web's shared assets.)
    static func aliceTitle(_ style: Font.TextStyle = .largeTitle) -> Font {
        .system(style, design: .serif)
    }
}

extension View {
    /// The paper behind a Form, including the band a grouped list otherwise
    /// leaves system-white below the last section.
    func aliceFormPaper(_ scheme: ColorScheme) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background { Palette.background(scheme).ignoresSafeArea() }
            .containerBackground(Palette.background(scheme), for: .navigation)
    }
}


/// The label of a `.borderedProminent` button on Alice's fills: the accent, or a state colour, both
/// light in the dark theme. The system's white label measured 1.2–2.8:1 there.
private struct OnAccentLabel: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.foregroundStyle(scheme == .dark ? Color.black : Color.white)
    }
}

extension View {
    func onAccentLabel() -> some View { modifier(OnAccentLabel()) }
}
