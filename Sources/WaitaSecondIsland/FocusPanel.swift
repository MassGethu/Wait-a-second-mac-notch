import IslandCore
import SwiftUI

struct FocusDraft {
    let topic: String
    let minutes: Int
    let mode: FocusMode

    var cleanTopic: String { topic.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isValid: Bool { (1...120).contains(cleanTopic.utf16.count) && (1...480).contains(minutes) }

    var browserCommand: Data? {
        guard isValid else { return nil }
        return try? JSONSerialization.data(withJSONObject: [
            "v": Bridge.protocolVersion, "type": "COMMAND", "command": "START_SESSION",
            "topic": cleanTopic, "minutes": minutes, "mode": mode.rawValue,
        ])
    }
}

struct FocusPanel: View {
    let model: IslandModel
    let now: Date
    @State private var topic = ""
    @State private var minutes = "25"
    @State private var mode: FocusMode = .light

    private let violet = Color(red: 0.72, green: 0.62, blue: 1)
    private let amber = Color(red: 0.98, green: 0.70, blue: 0.43)
    private var wide: Bool { model.pillWidth(at: now) >= 620 }
    private var active: FocusSnapshot? { model.focusPanelSession(at: now) }
    private var accent: Color {
        (active?.mode ?? (model.connected ? mode : .light)) == .strict ? amber : violet
    }
    private var draft: FocusDraft {
        FocusDraft(topic: topic, minutes: Int(minutes) ?? 0, mode: mode)
    }

    var body: some View {
        Group {
            if wide {
                HStack(spacing: 10) {
                    mainCard
                    contextCard.frame(width: 215)
                }
            } else {
                VStack(spacing: 6) {
                    mainCard
                    compactContext
                }
            }
        }
        .padding(.horizontal, wide ? 18 : 12)
        .padding(.vertical, 4)
    }

    private var mainCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Label(active == nil ? "Focus" : "Session in progress", systemImage: "timer")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(connectionLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if let session = active {
                running(session)
            } else {
                composer
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 17).fill(
                LinearGradient(colors: [accent.opacity(0.17), Color(white: 0.075)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
        }
        .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.11)).allowsHitTesting(false) }
    }

    private var connectionLabel: String {
        if model.localTimer != nil { return "Mac timer" }
        if !model.connected { return active == nil ? "Mac timer" : "Chrome disconnected" }
        return "Chrome connected"
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 7) {
            TextField("What are you working on?", text: $topic)
                .font(.system(size: 15, weight: .medium))
                .textFieldStyle(.plain)
                .padding(.horizontal, 9).frame(height: 31)
                .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 7))
                .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.12)).allowsHitTesting(false) }
                .accessibilityLabel("Focus goal")
                .onSubmit(start)
            HStack(spacing: 5) {
                ForEach([15, 25, 50], id: \.self) { duration in
                    Button { minutes = String(duration) } label: {
                        Text("\(duration)m")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .padding(.horizontal, 7).frame(height: 22)
                            .background(draft.minutes == duration ? accent.opacity(0.26) : .white.opacity(0.06), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(duration) minutes")
                    .accessibilityAddTraits(draft.minutes == duration ? .isSelected : [])
                }
                TextField("Min", text: $minutes)
                    .font(.system(size: 11).monospacedDigit())
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 43)
                    .accessibilityLabel("Custom duration in minutes")
                    .onSubmit(start)
                Spacer(minLength: 0)
                if model.connected {
                    Picker("Mode", selection: $mode) {
                        Text("Light").tag(FocusMode.light)
                        Text("Strict").tag(FocusMode.strict)
                    }
                    .labelsHidden().fixedSize()
                    .accessibilityLabel("Focus mode")
                }
            }
            .controlSize(.small)
            HStack(spacing: 8) {
                Button(action: start) {
                    Label(model.connected ? "Start session" : "Start Mac timer", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent).tint(accent)
                .foregroundStyle(.black)
                .disabled(!draft.isValid || model.focusRequestPending)
                if model.focusRequestPending {
                    ProgressView().controlSize(.small).accessibilityLabel("Waiting for Chrome")
                } else if model.connected, let quick = model.quickStart {
                    Button(action: model.startQuickFocus) {
                        Label("Quick start", systemImage: "bolt.fill")
                    }
                    .help("Start \(quick.topic) for \(quick.minutes.formatted()) minutes")
                    .accessibilityHint(quick.topic)
                }
            }
            .font(.system(size: 12, weight: .semibold))
            Text(composerHint)
                .font(.system(size: 10))
                .foregroundStyle(model.focusRequestMessage == nil ? Color.secondary : amber)
                .lineLimit(2)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private var composerHint: String {
        if let message = model.focusRequestMessage { return message }
        if model.focusRequestPending { return "Waiting for Chrome to confirm the start…" }
        if !(1...480).contains(draft.minutes) { return "Enter 1–480 minutes." }
        if draft.cleanTopic.utf16.count > 120 { return "Keep the goal to 120 characters." }
        if !model.connected { return "The timer runs locally without browser protection." }
        return mode == .strict ? "End Strict sessions in Chrome." : "Use the Chrome extension’s Light mode."
    }

    private func start() {
        model.startFocus(draft)
    }

    private func running(_ session: FocusSnapshot) -> some View {
        let remaining = session.remainingMs(at: now)
        let progress = Double(session.elapsedMs(at: now.epochMs)) / Double(max(1, session.plannedMs))
        let local = model.localTimer != nil
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 12) {
                Text(Clock.countdown(ms: remaining))
                    .font(.system(size: wide ? 40 : 31, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(accent)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .accessibilityLabel("\(Clock.countdown(ms: remaining)) remaining")
                VStack(alignment: .leading, spacing: 3) {
                    Text(session.topic)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(2)
                        .help(session.topic)
                    Text(local ? "Local · \(Clock.duration(ms: session.plannedMs))" :
                            "\(session.mode == .strict ? "Strict" : "Light") · \(Clock.duration(ms: session.plannedMs))")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            ProgressView(value: progress)
                .tint(accent)
                .accessibilityLabel("Session elapsed")
            HStack(spacing: 7) {
                if local {
                    Button("End timer", systemImage: "stop.fill", action: model.endLocalTimer)
                } else if model.connected {
                    if model.canSkip(at: now) {
                        Button("Skip", systemImage: "forward.end.fill") { model.send(.skipScheduled) }
                    }
                    Button("Add 5 min", systemImage: "plus") { model.send(.extend) }
                        .disabled(session.plannedDurationMinutes + 5 > 480 || remaining == 0)
                    Button(session.mode == .strict ? "End in Chrome" : "End", systemImage: "stop.fill") { model.send(.end) }
                }
            }
            .controlSize(.small)
            if !local, !model.connected {
                Text("Reconnect to Chrome to manage this session.")
                    .font(.system(size: 10)).foregroundStyle(amber).lineLimit(2)
            } else if let intervention = model.showsIntervention(at: now), !local {
                Text(intervention.resetting ? "Resetting in Chrome…" : "Intervention on \(intervention.siteName)")
                    .font(.system(size: 10)).foregroundStyle(amber).lineLimit(1)
            }
        }
    }

    private var contextCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Today").font(.system(size: 12, weight: .semibold))
                Spacer()
                statisticsButton
            }
            if let today = model.today, model.connected {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(Clock.minutes(today.focusMinutes))
                        .font(.system(size: 23, weight: .semibold, design: .rounded).monospacedDigit())
                    Text("focused").font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Text("\(today.attempts) attempts · \(today.redirects) redirected")
                    .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                if let reels = today.reels, let shorts = today.shorts {
                    Text("\(reels) reels · \(shorts) shorts")
                        .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
            } else {
                Text(model.connected ? "Waiting for session history…" : "Connect Chrome for browser activity.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 1)
            if model.connected, let next = model.nextSchedule, active == nil {
                Divider()
                Label(next.name, systemImage: "calendar").font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Text(Date(ms: next.at).formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            if model.offersTracking { trackingButton }
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 17))
        .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.08)).allowsHitTesting(false) }
    }

    private var compactContext: some View {
        HStack(spacing: 7) {
            if model.connected, let today = model.today {
                Text("\(Clock.minutes(today.focusMinutes)) focused today")
                    .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if model.offersTracking { trackingButton }
            statisticsButton
        }
        .padding(.horizontal, 3)
    }

    private var statisticsButton: some View {
        Button(action: model.openStats) { Label("Statistics", systemImage: "chart.bar.fill") }
            .controlSize(.small)
    }

    private var trackingButton: some View {
        Button("Count Reels & Shorts", systemImage: "plus.circle") { model.send(.enableTracking) }
            .font(.system(size: 10)).controlSize(.small)
    }
}
