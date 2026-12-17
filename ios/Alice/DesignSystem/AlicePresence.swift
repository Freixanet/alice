import SwiftUI

/// What Alice is doing, at a glance. Shown by `AlicePresenceOrb` and named in
/// words under it, so it is never colour or motion alone.
enum AlicePresenceState: Equatable, Sendable {
    /// Nothing under way, nothing waiting.
    case idle
    /// Writing an answer in her own chat.
    case thinking
    /// Agents are working on something she delegated.
    case working(agents: Int)
    /// Something waits on the person (a decision, a question).
    case needsYou(Int)
    /// Hermes cannot be reached; what is shown may be out of date.
    case offline

    var caption: String {
        switch self {
        case .idle: String(localized: "All quiet")
        case .thinking: String(localized: "Thinking…")
        case .working(let agents):
            agents == 1
                ? String(localized: "1 agent working")
                : String(localized: "\(agents) agents working")
        case .needsYou(let count):
            count == 1
                ? String(localized: "Needs you")
                : String(localized: "\(count) things need you")
        case .offline: String(localized: "Offline")
        }
    }

    var isActive: Bool {
        switch self {
        case .thinking, .working: true
        default: false
        }
    }
}

/// Alice's mark in the redesign: a small orb in her colours. A ring turns
/// while she or her agents work; a coral dot says something waits on you.
struct AlicePresenceOrb: View {
    let state: AlicePresenceState
    var size: CGFloat = 30

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var turning = false

    var body: some View {
        ZStack {
            Circle()
                .fill(AngularGradient(colors: Palette.presence, center: .center, angle: .degrees(200)))
                .overlay {
                    // A highlight, so it reads as a sphere rather than a sticker.
                    Circle()
                        .fill(RadialGradient(
                            colors: [.white.opacity(0.85), .white.opacity(0)],
                            center: UnitPoint(x: 0.34, y: 0.3), startRadius: 0, endRadius: size * 0.22
                        ))
                }
                .opacity(state == .offline ? 0.45 : 1)
                .saturation(state == .offline ? 0 : 1)
                .shadow(color: Palette.presence[0].opacity(scheme == .dark ? 0.5 : 0.4), radius: size * 0.25, y: size * 0.08)

            if state.isActive {
                Circle()
                    .trim(from: 0, to: 0.28)
                    .stroke(Palette.presence[0], style: StrokeStyle(lineWidth: max(1.5, size * 0.07), lineCap: .round))
                    .frame(width: size * 1.32, height: size * 1.32)
                    .rotationEffect(.degrees(turning ? 360 : 0))
                    .opacity(reduceMotion ? 0.8 : 1)
                    .onAppear {
                        guard !reduceMotion else { return }
                        withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) { turning = true }
                    }
                    .onDisappear { turning = false }
            }

            if case .needsYou = state {
                Circle()
                    .fill(Palette.attention(scheme))
                    .frame(width: size * 0.32, height: size * 0.32)
                    .overlay { Circle().stroke(Palette.background(scheme), lineWidth: 2) }
                    .offset(x: size * 0.36, y: -size * 0.36)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(Text("Alice"))
        .accessibilityValue(Text(state.caption))
    }
}

/// The soft colour behind the top of Alice's chat. It breathes slowly while
/// something is under way and holds still otherwise, or with Reduce Motion.
struct PresenceAura: View {
    let state: AlicePresenceState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var breathing = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack {
                RadialGradient(
                    colors: [tint, tint.opacity(0)],
                    center: UnitPoint(x: 0.5, y: -0.05),
                    startRadius: 0, endRadius: width * (breathing ? 0.95 : 0.8)
                )
            }
            .frame(width: width, height: proxy.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear(perform: updateBreathing)
        .onChange(of: state.isActive) { updateBreathing() }
    }

    private var tint: Color {
        switch state {
        case .needsYou: Palette.attention(scheme).opacity(0.16)
        case .offline: Color.gray.opacity(0.10)
        default: Palette.aura(scheme)
        }
    }

    private func updateBreathing() {
        guard state.isActive, !reduceMotion else {
            withAnimation(Motion.settle) { breathing = false }
            return
        }
        withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { breathing = true }
    }
}
