import Foundation

/// Turns two readings of the installation into the events between them.
///
/// Pure on purpose: this is the part that decides what a person gets told, so
/// it must be checkable without a server, a socket, or a phone. The caller
/// supplies the durable state it just read; this says what is new and hands
/// back the watermarks to store.
enum EventDigest {

    /// The result of comparing a reading against what Alice last saw.
    struct Result: Sendable {
        var events: [AliceEvent]
        var watermarks: EventWatermarks
    }

    /// Everything worth telling someone about, given the current routines and
    /// component health.
    ///
    /// The first reading only primes the watermarks. Announcing an
    /// installation's entire existing state the first time Alice looks at it
    /// would be noise, and worse, it would be wrong: none of it just happened.
    static func digest(
        routines: [JobRow],
        components: [HermesSystemComponent],
        since previous: EventWatermarks,
        now: Date = Date()
    ) -> Result {
        var marks = previous
        var events: [AliceEvent] = []

        for row in routines {
            guard let run = row.lastRun else { continue }
            let key = Self.key(for: row)
            let seen = marks.routineRuns[key]
            marks.routineRuns[key] = run
            guard previous.primed, seen == nil || run > seen! else { continue }
            if let event = Self.event(for: row, run: run, key: key) { events.append(event) }
        }

        for component in components {
            let status = component.status.lowercased()
            let seen = marks.componentStatus[component.name]
            marks.componentStatus[component.name] = status
            guard previous.primed, let seen, seen != status else { continue }
            if let event = Self.event(for: component, wasHealthy: Self.healthy(seen), now: now) {
                events.append(event)
            }
        }

        marks.primed = true
        return Result(events: events.sorted { $0.occurred > $1.occurred }, watermarks: marks)
    }

    /// What is wrong *right now*, as opposed to what changed.
    ///
    /// Activity is a record of things that happened; this is current state
    /// that can still be acted on, which is what a status line should count.
    /// Both are derived from the same reading, so they cannot disagree.
    static func attention(
        routines: [JobRow], components: [HermesSystemComponent],
        platforms: [HermesPlatformHealth]? = nil,
        assistants: [String: String] = [:],
        now: Date = Date()
    ) -> [AliceEvent] {
        var items: [AliceEvent] = []

        for component in components where !Self.healthy(component.status) {
            // "platforms: degraded" counts the channels below. With the channels
            // themselves in hand it is the same problem said worse — it cannot
            // say which one — so it gives way to them.
            if platforms != nil, Self.isChannelRollup(component.name) { continue }
            let label = Self.label(for: component.name)
            items.append(AliceEvent(
                id: "attention:component:\(component.name)",
                kind: .attention, severity: .needsAttention,
                title: label, summary: Self.consequence(for: component.name),
                detail: [component.status, component.state]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                occurred: now
            ))
        }

        for platform in platforms ?? [] where Self.isChannelProblem(platform) {
            let name = Self.label(for: platform.platform)
            let owner = platform.profile == "default" ? nil : platform.profile
            let assistant = owner.map { assistants[$0] ?? $0 }
            let advice = AlertAdvice.channel(
                platform: platform.platform, name: name, profile: platform.profile,
                state: platform.state, code: platform.errorCode, assistant: assistant
            )
            var event = AliceEvent(
                id: "attention:channel:\(platform.key)",
                kind: .attention, severity: .needsAttention, profile: owner,
                title: assistant.map { "\(name) · \($0)" } ?? name,
                summary: advice.headline,
                detail: platform.errorMessage ?? platform.state,
                occurred: now
            )
            event.advice = advice
            items.append(event)
        }

        for row in routines where Self.failed(row) == true && !AlertAdvice.driftIsSettled(row)
            && !Self.pausedOnPurpose(row) {
            let detail = Self.failureDetail(row)
            // Its last error stays on record while a new run is under way;
            // showing that run beats offering to start another one.
            let running = row.isRunning(now: now)
            let advice = running ? AlertAdvice.runningAgain : AlertAdvice.routineFailure(detail)
            var event = AliceEvent(
                id: "attention:routine:\(Self.key(for: row))",
                kind: .automationFailed, severity: running ? .needsAttention : .failure,
                profile: row.profile,
                title: row.name.isEmpty ? "An automation" : row.name,
                summary: advice.headline,
                detail: detail,
                occurred: row.lastRun ?? now,
                reference: AliceEvent.Reference(
                    profile: row.profile, routineKey: Self.key(for: row)
                )
            )
            event.advice = advice
            items.append(event)
        }

        return items.sorted { $0.severity > $1.severity }
    }

    /// What a component coming right means. "Messaging apps is working again"
    /// read as a repair of something unnamed; for the roll-up of channels it
    /// only ever means no channel has a problem left — including because one
    /// was switched off.
    static func recovery(for component: String, label: String) -> String {
        isChannelRollup(component) ? "No messaging app has a problem now." : "\(label) is working again."
    }

    /// The components whose changes go in the record. With each channel named
    /// in Needs attention, the "platforms" roll-up only repeats them without
    /// saying which, so its changes are left out of the record.
    static func digestComponents(
        _ components: [HermesSystemComponent], channelsKnown: Bool
    ) -> [HermesSystemComponent] {
        channelsKnown ? components.filter { !isChannelRollup($0.name) } : components
    }

    static func isChannelRollup(_ name: String) -> Bool {
        ["platforms", "messaging", "channels"].contains(name.lowercased())
    }

    /// Broken and worth someone's attention. `api_server` is the connection
    /// Alice itself talks over: if that is down, Alice is not reading this.
    static func isChannelProblem(_ platform: HermesPlatformHealth) -> Bool {
        !platform.isHealthy
            && platform.platform != "api_server"
            && !["disabled", "not_configured"].contains(platform.state)
    }

    /// What an alert looked like when it was dismissed.
    ///
    /// Current problems are read afresh every sync, so removing one from the
    /// list only lasted until the next read — a few seconds — and a dismissed
    /// alert came straight back. Dismissing is remembered against this instead:
    /// the alert stays hidden while the problem is the same, and returns when it
    /// changes. An automation's includes the run, so failing again brings it
    /// back; a channel's or component's includes its state and Hermes' words.
    static func fingerprint(_ event: AliceEvent) -> String {
        if event.kind == .automationFailed {
            return "\(event.id)|\(Int(event.occurred.timeIntervalSince1970))|\(event.detail ?? "")"
        }
        return "\(event.id)|\(event.detail ?? "")"
    }

    /// The alerts to show, and the dismissals still worth keeping.
    ///
    /// Anything still waiting on an answer is never hidden. With a complete
    /// reading, a dismissal whose alert is gone is dropped: the problem was
    /// fixed, and if it happens again it should be seen again.
    static func visible(
        _ items: [AliceEvent], dismissed: [String: String], completeReading: Bool
    ) -> (shown: [AliceEvent], dismissed: [String: String]) {
        let shown = items.filter { item in
            item.isActionable || dismissed[item.id] != fingerprint(item)
        }
        guard completeReading else { return (shown, dismissed) }
        let present = Set(items.map(\.id))
        return (shown, dismissed.filter { present.contains($0.key) })
    }

    /// A routine's identity is the pair, not the id: ids are `uuid4().hex[:12]`
    /// minted per profile store with no cross-profile uniqueness.
    static func key(for row: JobRow) -> String {
        "\(row.profile ?? "default")/\(row.id)"
    }

    private static func event(for row: JobRow, run: Date, key: String) -> AliceEvent? {
        let failed = Self.failed(row)
        // A run Hermes has not classified is not a failure and not a success.
        // Saying either would be inventing the outcome.
        guard failed != nil else { return nil }
        let name = row.name.isEmpty ? "An automation" : row.name
        return AliceEvent(
            id: "routine:\(key):\(Int(run.timeIntervalSince1970))",
            kind: failed! ? .automationFailed : .automationSucceeded,
            severity: failed! ? .failure : .informational,
            profile: row.profile,
            title: name,
            summary: failed!
                ? "This automation did not finish."
                : "This automation finished.",
            detail: failed! ? Self.failureDetail(row) : row.lastStatus,
            occurred: run,
            reference: AliceEvent.Reference(profile: row.profile, routineKey: key)
        )
    }

    /// Switched off by its owner: its last error is history, not something
    /// to do. One Hermes paused itself (it gives a reason) still counts.
    static func pausedOnPurpose(_ row: JobRow) -> Bool {
        row.isPaused && (row.pausedReason?.isEmpty ?? true)
    }

    /// `nil` when Hermes reported no outcome for the run.
    static func failed(_ row: JobRow) -> Bool? {
        if let error = row.lastError, !error.isEmpty { return true }
        if let delivery = row.lastDeliveryError, !delivery.isEmpty { return true }
        guard let status = row.lastStatus?.lowercased(), !status.isEmpty else { return nil }
        if ["ok", "success", "succeeded", "done", "completed"].contains(status) { return false }
        if ["error", "failed", "failure", "timeout", "cancelled"].contains(status) { return true }
        return nil
    }

    static func failureDetail(_ row: JobRow) -> String? {
        for candidate in [row.lastError, row.lastDeliveryError, row.lastFireError, row.lastStatus] {
            if let candidate, !candidate.isEmpty { return candidate }
        }
        return nil
    }

    private static func event(
        for component: HermesSystemComponent, wasHealthy: Bool, now: Date
    ) -> AliceEvent? {
        let healthy = Self.healthy(component.status)
        guard healthy != wasHealthy else { return nil }
        let label = Self.label(for: component.name)
        return AliceEvent(
            id: "component:\(component.name):\(component.status.lowercased())",
            kind: healthy ? .recovered : .attention,
            severity: healthy ? .informational : .needsAttention,
            profile: nil,
            title: label,
            summary: healthy
                ? Self.recovery(for: component.name, label: label)
                : Self.consequence(for: component.name),
            detail: [component.status, component.state]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " · "),
            occurred: now
        )
    }

    /// Hermes reports component status as a word. Only the words it uses for
    /// "this is fine" count as fine; an unfamiliar one is treated as healthy
    /// rather than raising an alarm Alice cannot justify.
    static func healthy(_ status: String) -> Bool {
        !["error", "failed", "failure", "disconnected", "fatal", "stopped",
          "degraded", "unhealthy", "missing", "expired"]
            .contains(status.lowercased())
    }

    /// Hermes' component names are its own vocabulary. Where Alice has a human
    /// word for one it uses it, and where it does not it keeps Hermes' name
    /// rather than inventing something that matches no documentation.
    static func label(for component: String) -> String {
        switch component.lowercased() {
        case "gateway": "Alice's connection"
        case "telegram": "Telegram"
        case "whatsapp": "WhatsApp"
        case "discord": "Discord"
        case "slack": "Slack"
        case "signal": "Signal"
        case "email", "mail": "Email"
        case "cron", "scheduler": "Automations"
        case "mcp": "Integrations"
        case "memory": "Memory"
        case "models", "providers": "Models"
        case "platforms", "messaging", "channels": "Messaging apps"
        case "tools", "toolsets": "Tools"
        case "skills": "Skills"
        case "storage", "disk": "Storage"
        default:
            // Hermes' internal name, made presentable rather than printed raw.
            // "platforms" arriving verbatim, lower-cased, under the sentence
            // "platforms needs attention" told a reader nothing at all.
            component
                .replacingOccurrences(of: "_", with: " ")
                .replacingOccurrences(of: "-", with: " ")
                .capitalized
        }
    }

    /// What a component being unwell actually means for the person reading.
    ///
    /// "X needs attention" is the shape of a status, not an explanation. Where
    /// Alice knows the consequence it says the consequence; where it does not,
    /// it says plainly that it does not, rather than dressing up a shrug.
    static func consequence(for component: String) -> String {
        switch component.lowercased() {
        case "gateway":
            "Alice can't reach the computer running Hermes, so nothing will run until it's back."
        case "telegram", "whatsapp", "discord", "slack", "signal",
             "platforms", "messaging", "channels":
            "Messages sent through this app won't arrive, and automations that deliver there will fail."
        case "cron", "scheduler":
            "Scheduled automations aren't running right now."
        case "mcp":
            "An integration is disconnected, so the abilities it adds aren't available."
        case "memory":
            "Alice may not remember things it learned about you."
        case "models", "providers":
            "Alice can't reach the service that does the thinking — replies will fail."
        case "storage", "disk":
            "The computer is low on space, which can stop work from being saved."
        default:
            "Hermes reported a problem here. The exact wording is under More details."
        }
    }
}
