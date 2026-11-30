import SwiftUI

// What the Pi reports about itself. A missing reading shows as a dash: the Pi could not take
// it, and showing zero would claim something false. The last result is kept in the shell's in
// memory cache; a failed refresh keeps the readings on screen and says so, and the screen has the
// four states of contract 7.5.
struct SystemView: View {
    @EnvironmentObject private var cache: ScreenCache
    static let cacheKey = "system.details"

    // The order a failure matters in: voice is the product, the server feeds this app,
    // and the tunnel is what reaches the Pi from outside
    private let services: [(key: String, label: String)] = [
        ("miles-voice", "Voice"),
        ("miles-server", "Server"),
        ("miles-tunnel", "Tunnel"),
    ]

    private var fetched: Fetched<SystemDetails> { cache.fetched(Self.cacheKey, as: SystemDetails.self) }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    SectionBody(fetched: fetched, failureMessage: "Could not reach the Pi.",
                                retry: { Task { await retry() } }) { details in
                        SectionLabel("Services")
                        CardGroup {
                            ForEach(services, id: \.key) { service in
                                serviceRow(label: service.label, running: details.services[service.key] ?? nil)
                            }
                        }

                        SectionLabel("Health").padding(.top, Theme.Space.gap)
                        CardGroup {
                            readingRow("Uptime", uptime(details.uptimeHours))
                            readingRow("Core temperature", details.coreTempF.map { String(format: "%.1f°F", $0) })
                            readingRow("Voice restarts", details.voiceServiceRestarts.map(String.init))
                        }

                        SectionLabel("Conversation").padding(.top, Theme.Space.gap)
                        CardGroup {
                            readingRow("Median latency", details.medianLatencyMs.map { String(format: "%.1fs", $0 / 1000) })
                            readingRow("Turns served", details.turnsServed.map(String.init))
                            readingRow("Active memories", details.activeMemories.map(String.init))
                        }

                        SectionLabel("Build").padding(.top, Theme.Space.gap)
                        CardGroup {
                            readingRow("Commit", details.gitCommit)
                            readingRow("Whisper", details.whisperModel)
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.margin)
            }
            .refreshable { await load() }
            .novaScrollEdgeFade()
            .novaHeaderBar {
                ScreenHeader(title: "Diagnostics", padded: false) {
                    RoundIconButton("arrow.clockwise", accessibilityLabel: "Refresh", style: .glass) {
                        Task { await load() }
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
    }

    // No red in this app, so down is told apart by a hollow dot and the word, not a colour
    private func serviceRow(label: String, running: Bool?) -> some View {
        let word = running.map { $0 ? "Running" : "Down" } ?? "Unknown"
        return HStack(spacing: Theme.Space.gap) {
            Circle()
                .strokeBorder(running == true ? Theme.accent : Theme.textMuted, lineWidth: 1.5)
                .background(Circle().fill(running == true ? Theme.accent : .clear))
                .frame(width: 9, height: 9)
                .accessibilityHidden(true)

            Text(label)
                .novaText(Theme.TypeSize.body)
                .foregroundStyle(Theme.textPrimary)

            Spacer(minLength: Theme.Space.gap)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if running == false {
                    Image(systemName: Theme.warningSymbol)
                        .fontWeight(Theme.Icon.weight)
                        .accessibilityHidden(true)
                }
                Text(word)
            }
            .novaText(Theme.TypeSize.card, weight: running == false ? .semibold : .regular)
            .foregroundStyle(running == true ? Theme.accent : Theme.textPrimary)
        }
        .padding(.horizontal, Theme.Space.cardPadding)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTouch + 8, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func readingRow(_ label: String, _ value: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.gap) {
            Text(label)
                .novaText(Theme.TypeSize.card)
                .foregroundStyle(Theme.textMuted)
                .multilineTextAlignment(.leading)
            Spacer(minLength: Theme.Space.gap)
            Text(value ?? "—")
                .novaText(Theme.TypeSize.card)
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, Theme.Space.cardPadding)
        .padding(.vertical, Theme.Space.buttonGap)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTouch, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func uptime(_ hours: Double?) -> String? {
        guard let hours else { return nil }
        let days = Int(hours / 24)
        let rest = Int(hours.truncatingRemainder(dividingBy: 24))
        return days > 0 ? "\(days)d \(rest)h" : String(format: "%.1fh", hours)
    }

    private func load() async {
        await cache.load(Self.cacheKey, as: SystemDetails.self) { try await APIService.fetchStatusDetails() }
    }

    private func retry() async {
        await cache.retry(Self.cacheKey, as: SystemDetails.self) { try await APIService.fetchStatusDetails() }
    }
}
