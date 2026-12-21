import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct DashboardView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var store: LocalStore
    @State private var selection: SidebarItem = .home

    init(model: AppModel) {
        self.model = model
        store = model.store
    }

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(selection: $selection, store: store)
            Divider().overlay(Theme.hairline)
            ZStack {
                AppBackground()
                Group {
                    switch selection {
                    case .home: HomeView(coordinator: model.coordinator, store: model.store)
                    case .history: HistoryView(store: model.store)
                    case .dictionary: DictionaryView(store: model.store)
                    case .settings: SettingsView(store: model.store, coordinator: model.coordinator)
                    }
                }
            }
        }
        // Every label reads L10n.current, so switching language rebuilds the tree.
        .id(store.settings.uiLanguage)
        .background(Theme.inkDeep)
        .preferredColorScheme(.dark)
        .tint(Theme.amber)
    }
}

// MARK: - Sidebar

private struct Sidebar: View {
    @Binding var selection: SidebarItem
    @ObservedObject var store: LocalStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.amberGradient)
                        .frame(width: 28, height: 28)
                        .shadow(color: Theme.amber.opacity(0.45), radius: 10, y: 3)
                    Image(systemName: "waveform")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.inkDeep)
                }
                Text("DonTypeless")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 30)
            .padding(.bottom, 26)

            VStack(spacing: 3) {
                ForEach(SidebarItem.allCases) { item in
                    SidebarRow(item: item, isSelected: selection == item) { selection = item }
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 6) {
                LanguageSwitch(language: $store.settings.uiLanguage)
                    .padding(.bottom, 10)
                Eyebrow(text: store.settings.useDeepgramEngine ? "Cloud engine on" : "Private by design")
                Text(tr(store.settings.useDeepgramEngine ? "Audio is sent to Deepgram." : "Audio never leaves this Mac."))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(AppVersion.displayString)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textTertiary.opacity(0.7))
                    .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 18)
        }
        .frame(width: 202)
        .background(
            ZStack {
                Theme.ink
                LinearGradient(colors: [Theme.amber.opacity(0.05), .clear],
                               startPoint: .top, endPoint: .center)
            }
        )
    }
}

/// Flags that change the interface language, always visible in the sidebar.
private struct LanguageSwitch: View {
    @Binding var language: UILanguage

    var body: some View {
        HStack(spacing: 4) {
            ForEach(UILanguage.allCases) { option in
                Button { language = option } label: {
                    Text(option.flag)
                        .font(.system(size: 17))
                        .opacity(language == option ? 1 : 0.45)
                        .frame(width: 38, height: 28)
                        .background(language == option ? Theme.amber.opacity(0.18) : .clear,
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(language == option ? Theme.amber.opacity(0.6) : Theme.hairline))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(option.name)
                .accessibilityLabel(option.name)
                .accessibilityAddTraits(language == option ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Interface language"))
    }
}

private struct SidebarRow: View {
    let item: SidebarItem
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: item.icon)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 18)
                Text(tr(item.rawValue)).font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? Theme.inkDeep : (hovering ? Theme.textPrimary : Theme.textSecondary))
            .padding(.horizontal, 11)
            .frame(height: 34)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.amberGradient)
                        .shadow(color: Theme.amber.opacity(0.30), radius: 10, y: 3)
                } else if hovering {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.055))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Page chrome

private struct Page<Content: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.pageSpacing) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr(title))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    if let subtitle {
                        Text(tr(subtitle)).font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(.bottom, 4)
                content
            }
            .frame(maxWidth: 880, alignment: .leading)
            .padding(.horizontal, 34).padding(.top, 34).padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollContentBackground(.hidden)
    }
}

private struct SectionHeader: View {
    let title: String
    let subtitle: String
    let icon: String
    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.amber)
                .frame(width: 28, height: 28)
                .background(Theme.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.amber.opacity(0.22)))
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(title)).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                Text(tr(subtitle)).font(.system(size: 11.5)).foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Inline warning / info strip used for Whisper and model advice.
private struct AdviceStrip: View {
    enum Kind { case warning, info, good }
    let kind: Kind
    let title: String
    var detail: String?

    private var color: Color {
        switch kind {
        case .warning: Theme.amber
        case .info: Theme.textSecondary
        case .good: Theme.success
        }
    }
    private var icon: String {
        switch kind {
        case .warning: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        case .good: "checkmark.circle.fill"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon).font(.system(size: 12)).foregroundStyle(color).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(tr(title)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                if let detail {
                    Text(tr(detail)).font(.system(size: 11.5)).foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(color.opacity(0.22)))
    }
}

/// Amber segmented control for the output mode.
private struct ModeSwitch: View {
    @Binding var mode: OutputMode
    var disabled = false

    var body: some View {
        HStack(spacing: 3) {
            ForEach(OutputMode.allCases) { option in
                Button { mode = option } label: {
                    Text(tr(option.title))
                        .fixedSize()
                        .font(.system(size: 12, weight: mode == option ? .semibold : .medium))
                        .foregroundStyle(mode == option ? Theme.inkDeep : Theme.textSecondary)
                        .padding(.horizontal, 16)
                        .frame(height: 28)
                        .background {
                            if mode == option {
                                Capsule().fill(Theme.amberGradient)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.black.opacity(0.35), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline))
        .opacity(disabled ? 0.5 : 1)
        .disabled(disabled)
        .animation(.easeOut(duration: 0.16), value: mode)
    }
}

private struct Kbd: View {
    let label: String
    var body: some View {
        Text(label)
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.amber)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.amber.opacity(0.35)))
            .shadow(color: Theme.amber.opacity(0.18), radius: 12)
    }
}

// MARK: - Home

private struct HomeView: View {
    @ObservedObject var coordinator: DictationCoordinator
    @ObservedObject var store: LocalStore

    var body: some View {
        Page(title: "Home") {
            hero
            HStack(alignment: .top, spacing: 14) {
                statusCard
                metricsCard
            }
            statsCard
            HStack(spacing: 22) {
                Label(tr(store.settings.useDeepgramEngine ? "Audio goes to Deepgram" : "Audio stays local"), systemImage: "waveform")
                Label(tr("Never auto-sends"), systemImage: "return.left")
                Label(tr("History stays local"), systemImage: "lock")
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.textTertiary)
            .padding(.horizontal, 4)
        }
    }

    private var hero: some View {
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 7) {
                        Circle().fill(statusColor).frame(width: 6, height: 6)
                            .shadow(color: statusColor, radius: 5)
                        Text(tr(coordinator.statusMessage))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(Color.white.opacity(0.06), in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.hairline))

                    Text(tr(heroTitle))
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(colors: [Theme.textPrimary, Theme.amberBright.opacity(0.85)],
                                           startPoint: .leading, endPoint: .trailing)
                        )
                    Text(tr("Press the shortcut again to finish."))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }

                HStack(spacing: 14) {
                    Button(action: coordinator.toggle) {
                        Label(tr(coordinator.state == .recording ? "Finish recording" : "Start dictating"),
                              systemImage: coordinator.state == .recording ? "stop.fill" : "mic.fill")
                    }
                    .buttonStyle(AmberButtonStyle())
                    .disabled(coordinator.state == .processing)

                    if coordinator.state == .processing {
                        Button(tr("Cancel"), action: coordinator.cancel).buttonStyle(GhostButtonStyle(destructive: true))
                    }
                    Spacer(minLength: 0)
                }

                // Stacked, so translated labels still fit next to a notice.
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: "Output mode")
                    ModeSwitch(mode: $store.settings.outputMode, disabled: coordinator.state == .processing)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Right column: shortcut hint on top, live notices anchored to the bottom.
            VStack(alignment: .trailing, spacing: 14) {
                Kbd(label: store.settings.hotkeyMode == .fn ? "fn" : "⌃ ⌥")
                Spacer(minLength: 0)
                if !notices.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(notices) { notice in HeroNoticeView(notice: notice) }
                    }
                }
            }
            .frame(width: notices.isEmpty ? nil : 330, alignment: .trailing)
        }
        .padding(26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.10), Color(white: 0.045)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                MeshCanvas(spacing: 26, lineOpacity: 0.05, dotOpacity: 0.14)
                    .mask(
                        RadialGradient(colors: [.white, .white.opacity(0.25), .clear],
                                       center: .topTrailing, startRadius: 20, endRadius: 520)
                    )
                RadialGradient(colors: [Theme.amber.opacity(coordinator.state == .recording ? 0.28 : 0.16), .clear],
                               center: UnitPoint(x: 0.92, y: 0.12), startRadius: 0, endRadius: 380)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous))
        }
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
                .strokeBorder(Theme.edgeHighlight, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.6), radius: 26, y: 14)
        .animation(.easeInOut(duration: 0.25), value: coordinator.state)
    }

    /// Everything the user must know right now, shown inside the hero.
    private var notices: [HeroNotice] {
        var items: [HeroNotice] = []
        if let error = coordinator.lastError {
            items.append(HeroNotice(kind: .error, title: "Dictation failed", detail: error))
        }
        if !coordinator.pasteAccessGranted {
            items.append(HeroNotice(kind: .warning,
                                    title: "Direct paste is off",
                                    detail: "macOS blocks ⌘V until DonTypeless is allowed in Privacy & Security → Accessibility.",
                                    actionTitle: "Grant access",
                                    action: coordinator.openAccessibilitySettings))
        }
        if let rejection = coordinator.lastGuardRejection {
            items.append(HeroNotice(kind: .warning, title: rejection.explanation, detail: rejection.advice))
        }
        if let delivery = coordinator.lastDelivery, delivery != .pasted, coordinator.pasteAccessGranted {
            items.append(HeroNotice(kind: .warning, title: delivery.statusMessage, detail: delivery.detail))
        }
        return Array(items.prefix(2))
    }

    private var statusCard: some View {
        SurfaceCard {
            SectionHeader(title: "System status",
                          subtitle: "Permissions and local engine",
                          icon: "checkmark.shield")
            Divider().overlay(Theme.hairline)
            Text(tr("Check the permissions DonTypeless needs to record and paste."))
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(tr("Microphone")) { openPrivacy("Privacy_Microphone") }.buttonStyle(GhostButtonStyle())
                Button(tr("Paste access")) { coordinator.openAccessibilitySettings() }.buttonStyle(GhostButtonStyle())
            }
        }
    }

    private var metricsCard: some View {
        SurfaceCard {
            SectionHeader(title: "Last run", subtitle: "Where the time went", icon: "gauge.with.dots.needle.50percent")
            Divider().overlay(Theme.hairline)
            if let metrics = coordinator.lastMetrics {
                if let spoken = metrics.spokenSeconds {
                    MetricRow(label: "Speech captured", value: spoken, total: metrics.total)
                }
                MetricRow(label: "Preparation", value: metrics.preparation, total: metrics.total)
                MetricRow(label: "Transcription", value: metrics.transcription, total: metrics.total)
                MetricRow(label: "Formatting", value: metrics.formatting, total: metrics.total)
                MetricRow(label: "Paste / fallback", value: metrics.delivery, total: metrics.total)
                Divider().overlay(Theme.hairline)
                MetricRow(label: "Total", value: metrics.total, total: metrics.total, emphasized: true)
                if let rtf = metrics.realTimeFactor {
                    Divider().overlay(Theme.hairline)
                    HStack {
                        Text(tr("Real-time factor"))
                            .font(.system(size: 12.5)).foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text(String(format: "%.2f×", rtf))
                            .font(.system(size: 12.5, design: .monospaced)).foregroundStyle(Theme.textPrimary)
                    }
                    Text(tr("Processing time per second of speech — the fair number to compare across engines, since it already discounts how long you talked. 1.00× keeps up with your speech; lower is faster than real time."))
                        .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(tr("Timing appears here after your next completed dictation."))
                    .font(.system(size: 12.5)).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var statsCard: some View {
        SurfaceCard {
            SectionHeader(title: "Stats", subtitle: "All-time, across every dictation", icon: "chart.bar.fill")
            Divider().overlay(Theme.hairline)
            let stats = lifetimeStats
            if stats.count == 0 {
                Text(tr("Stats appear here after your first completed dictation."))
                    .font(.system(size: 12.5)).foregroundStyle(Theme.textSecondary)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    StatTile(icon: "mic.fill", label: "Dictations", value: "\(stats.count)")
                    StatTile(icon: "waveform", label: "Total spoken", value: stats.totalSpokenText)
                    StatTile(icon: "text.alignleft", label: "Total words", value: "\(stats.totalWords)")
                    StatTile(icon: "speedometer", label: "Avg. real-time factor", value: stats.avgRTFText)
                    StatTile(icon: "clock.arrow.circlepath", label: "Time saved vs. typing", value: stats.timeSavedText)
                    StatTile(icon: "text.book.closed", label: "Dictionary entries", value: "\(store.dictionary.count)")
                }
            }
        }
    }

    private struct LifetimeStats {
        let count: Int
        let totalSpokenSeconds: Double
        let totalWords: Int
        let avgRTF: Double?
        /// Rough typing baseline (~40 wpm average) versus how long the
        /// dictations actually took end to end, so "time saved" is at least
        /// grounded in a number instead of invented outright.
        let timeSavedSeconds: Double

        var totalSpokenText: String {
            let minutes = totalSpokenSeconds / 60
            return minutes >= 1 ? String(format: "%.1f min", minutes) : String(format: "%.0fs", totalSpokenSeconds)
        }
        var avgRTFText: String {
            guard let avgRTF else { return "—" }
            return String(format: "%.2f×", avgRTF)
        }
        var timeSavedText: String {
            guard timeSavedSeconds > 0 else { return "—" }
            let minutes = timeSavedSeconds / 60
            return minutes >= 1 ? String(format: "%.1f min", minutes) : String(format: "%.0fs", timeSavedSeconds)
        }
    }

    private var lifetimeStats: LifetimeStats {
        let items = store.transcripts
        let totalSpoken = items.compactMap(\.spokenSeconds).reduce(0, +)
        let totalWords = items.reduce(0) { $0 + $1.wordCount }
        let rtfs = items.compactMap { item -> Double? in
            guard let spoken = item.spokenSeconds, spoken > 0, let seconds = item.seconds else { return nil }
            return seconds / spoken
        }
        let avgRTF = rtfs.isEmpty ? nil : rtfs.reduce(0, +) / Double(rtfs.count)
        // Typing baseline: ~40 wpm is a common average typing speed, so the
        // same words typed by hand would have taken totalWords/40 minutes.
        // "Saved" is that baseline minus the actual dictation time.
        let typingSeconds = Double(totalWords) / 40 * 60
        let dictationSeconds = items.compactMap(\.seconds).reduce(0, +) + totalSpoken
        let saved = max(0, typingSeconds - dictationSeconds)
        return LifetimeStats(count: items.count, totalSpokenSeconds: totalSpoken, totalWords: totalWords,
                             avgRTF: avgRTF, timeSavedSeconds: saved)
    }

    private var statusColor: Color {
        switch coordinator.state {
        case .idle: Theme.success
        case .recording: Theme.amber
        case .processing: Theme.amberBright
        case .failed: Theme.danger
        }
    }
    private var heroTitle: String {
        switch coordinator.state {
        case .recording: "Listening…"
        case .processing: coordinator.processingPhase?.title ?? "Processing…"
        case .failed: "Ready when you are"
        case .idle: "Speak. Refine. Paste."
        }
    }
    private func openPrivacy(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}

private struct StatTile: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
            Text(value).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Theme.textPrimary)
            Text(tr(label)).font(.system(size: 10.5)).foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct HeroNotice: Identifiable {
    enum Kind { case warning, error }
    let id = UUID()
    let kind: Kind
    let title: String
    var detail: String?
    var actionTitle: String?
    var action: (() -> Void)?
}

/// Compact notice rendered inside the hero card.
private struct HeroNoticeView: View {
    let notice: HeroNotice
    private var color: Color { notice.kind == .error ? Theme.danger : Theme.amber }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: notice.kind == .error ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(color)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(tr(notice.title))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = notice.detail {
                    Text(tr(detail))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let title = notice.actionTitle, let action = notice.action {
                    Button(tr(title), action: action)
                        .buttonStyle(GhostButtonStyle())
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(color.opacity(0.25)))
    }
}

private struct MetricRow: View {
    let label: String
    let value: TimeInterval
    var total: TimeInterval = 0
    var emphasized = false

    private var fraction: Double {
        guard total > 0, !emphasized else { return 0 }
        return min(1, value / total)
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text(tr(label))
                    .font(.system(size: 12.5, weight: emphasized ? .semibold : .regular))
                    .foregroundStyle(emphasized ? Theme.textPrimary : Theme.textSecondary)
                Spacer()
                Text(value.formatted(.number.precision(.fractionLength(2))) + "s")
                    .font(.system(size: 12.5, weight: emphasized ? .bold : .medium, design: .monospaced))
                    .foregroundStyle(emphasized ? Theme.amber : Theme.textPrimary)
            }
            if fraction > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.06))
                        Capsule().fill(Theme.amber.opacity(0.55)).frame(width: geo.size.width * fraction)
                    }
                }
                .frame(height: 3)
            }
        }
    }
}

// MARK: - History

private struct HistoryView: View {
    @ObservedObject var store: LocalStore
    @State private var query = ""
    @State private var confirmClear = false

    private var visible: [Transcript] {
        query.isEmpty ? store.transcripts : store.transcripts.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    /// Buckets only show up once they actually have something in them — a
    /// dictation history that started yesterday has no "last month" section
    /// yet, and inventing an empty one would just be clutter.
    private enum Bucket: CaseIterable {
        case last3h, last24h, last3d, lastWeek, lastFortnight, lastMonth, lastYear, older

        var title: String {
            switch self {
            case .last3h: "Last 3 hours"
            case .last24h: "Last 24 hours"
            case .last3d: "Last 3 days"
            case .lastWeek: "Last week"
            case .lastFortnight: "Last fortnight"
            case .lastMonth: "Last month"
            case .lastYear: "Last year"
            case .older: "Older"
            }
        }

        /// Upper bound in seconds-ago; an item falls into the first bucket
        /// whose bound it's still within.
        var boundSeconds: TimeInterval {
            switch self {
            case .last3h: 3 * 3600
            case .last24h: 24 * 3600
            case .last3d: 3 * 24 * 3600
            case .lastWeek: 7 * 24 * 3600
            case .lastFortnight: 14 * 24 * 3600
            case .lastMonth: 30 * 24 * 3600
            case .lastYear: 365 * 24 * 3600
            case .older: .infinity
            }
        }
    }

    private func bucket(for date: Date) -> Bucket {
        let age = Date.now.timeIntervalSince(date)
        return Bucket.allCases.first { age <= $0.boundSeconds } ?? .older
    }

    private var groups: [(bucket: Bucket, items: [Transcript])] {
        let grouped = Dictionary(grouping: visible) { bucket(for: $0.createdAt) }
        return Bucket.allCases.compactMap { bucket in
            guard let items = grouped[bucket], !items.isEmpty else { return nil }
            return (bucket, items)
        }
    }

    var body: some View {
        Page(title: "History", subtitle: "Every completed dictation, stored only on this Mac.") {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Theme.textTertiary)
                TextField(tr("Search transcripts"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textPrimary)
                Button(tr("Delete all")) { confirmClear = true }
                    .buttonStyle(GhostButtonStyle(destructive: true))
                    .disabled(store.transcripts.isEmpty)
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Theme.surfaceSunken, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.hairline))

            if visible.isEmpty {
                SurfaceCard(padding: 40) {
                    VStack(spacing: 10) {
                        Image(systemName: "text.bubble").font(.system(size: 28)).foregroundStyle(Theme.textTertiary)
                        Text(tr("No transcripts")).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                        Text(tr("Completed dictations will appear here."))
                            .font(.system(size: 12.5)).foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    Eyebrow(text: group.bucket.title)
                    SurfaceCard(padding: 0) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                                HistoryRow(item: item) {
                                    if let sourceIndex = store.transcripts.firstIndex(where: { $0.id == item.id }) {
                                        store.deleteTranscripts(at: IndexSet(integer: sourceIndex))
                                    }
                                }
                                if index < group.items.count - 1 {
                                    Divider().overlay(Theme.hairline).padding(.leading, 18)
                                }
                            }
                        }
                    }
                }
            }
        }
        .confirmationDialog(tr("Delete all local history?"), isPresented: $confirmClear) {
            Button(tr("Delete all"), role: .destructive) { store.clearHistory() }
        }
    }
}

private struct HistoryRow: View {
    let item: Transcript
    let onDelete: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.text)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(3.5)
                .textSelection(.enabled)
            TranscriptMetadata(item: item)
            HStack {
                Text(item.createdAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: L10n.locale)))
                    .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.text, forType: .string)
                    copied = true
                } label: {
                    Label(tr(copied ? "Copied" : "Copy"), systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(GhostButtonStyle())
                Button(action: onDelete) { Image(systemName: "trash") }
                    .buttonStyle(GhostButtonStyle(destructive: true))
                    .accessibilityLabel(tr("Delete transcript"))
            }
        }
        .padding(18)
    }
}

// MARK: - Dictionary

/// Per-run facts, so two dictations can actually be compared: how long you spoke
/// versus how long the machine took, and which engines produced the result.
private struct TranscriptMetadata: View {
    let item: Transcript

    var body: some View {
        let chips = chips
        if !chips.isEmpty {
            HStack(spacing: 5) {
                ForEach(chips, id: \.self) { chip in
                    HStack(spacing: 4) {
                        Image(systemName: chip.icon).font(.system(size: 9))
                        Text(chip.text).font(.system(size: 10, design: chip.mono ? .monospaced : .default))
                    }
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.white.opacity(0.045), in: Capsule())
                }
                Spacer(minLength: 0)
            }
        }
    }

    private struct Chip: Hashable {
        let icon: String
        let text: String
        var mono = false
    }

    private var chips: [Chip] {
        var result: [Chip] = []
        if let spoken = item.spokenText {
            result.append(Chip(icon: "mic", text: trf("%@ spoken", spoken), mono: true))
        }
        if let processing = item.processingText {
            result.append(Chip(icon: "timer", text: trf("%@ to paste", processing), mono: true))
        }
        result.append(Chip(icon: "text.alignleft", text: trf("%d words", item.wordCount), mono: true))
        if let wpm = item.wordsPerMinute {
            result.append(Chip(icon: "speedometer", text: trf("%d wpm", wpm), mono: true))
        }
        if let model = item.whisperModel {
            result.append(Chip(icon: "waveform", text: Self.shorten(model)))
        }
        if let model = item.formattingModel {
            result.append(Chip(icon: "sparkles", text: model))
        }
        if let format = item.captureFormat {
            result.append(Chip(icon: "waveform.path", text: format))
        }
        return result
    }

    /// "ggml-small.bin" reads better as "small".
    private static func shorten(_ file: String) -> String {
        file.replacingOccurrences(of: "ggml-", with: "")
            .replacingOccurrences(of: ".bin", with: "")
    }
}

private struct DictionaryView: View {
    @ObservedObject var store: LocalStore
    @State private var newWord = ""

    var body: some View {
        Page(title: "Dictionary",
             subtitle: "Names and terms taught to both local Whisper and the formatter.") {
            AdviceStrip(kind: .info,
                        title: "These terms now bias speech recognition too",
                        detail: "DonTypeless sends them to whisper-cli as an initial prompt, so unusual names are recognised instead of only corrected afterwards.")
            SurfaceCard(padding: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill").foregroundStyle(Theme.amber)
                    TextField(tr("Name or custom term"), text: $newWord)
                        .textFieldStyle(.plain).font(.system(size: 13))
                        .foregroundStyle(Theme.textPrimary)
                        .onSubmit(add)
                    Button(tr("Add"), action: add).buttonStyle(GhostButtonStyle()).disabled(trimmed.isEmpty)
                }
                .padding(16)
                if !store.dictionary.isEmpty { Divider().overlay(Theme.hairline) }
                ForEach($store.dictionary) { $entry in
                    HStack(spacing: 10) {
                        Image(systemName: "textformat").font(.system(size: 12)).foregroundStyle(Theme.textTertiary)
                        TextField(tr("Term"), text: $entry.value)
                            .textFieldStyle(.plain).font(.system(size: 13))
                            .foregroundStyle(Theme.textPrimary)
                        Button { store.dictionary.removeAll { $0.id == entry.id } } label: { Image(systemName: "trash") }
                            .buttonStyle(GhostButtonStyle(destructive: true))
                            .accessibilityLabel(tr("Delete term"))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 9)
                }
                if !store.dictionary.isEmpty { Color.clear.frame(height: 8) }
            }
        }
    }

    private var trimmed: String { newWord.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func add() {
        guard !trimmed.isEmpty,
              !store.dictionary.contains(where: { $0.value.caseInsensitiveCompare(trimmed) == .orderedSame }) else { return }
        store.dictionary.append(.init(id: UUID(), value: trimmed))
        newWord = ""
    }
}

// MARK: - Settings

private struct SettingsView: View {
    @ObservedObject var store: LocalStore
    @ObservedObject var coordinator: DictationCoordinator
    @StateObject private var catalog = ModelCatalogStore()
    @StateObject private var library = WhisperModelLibrary()
    @State private var formattingKey = ""
    @State private var formattingKeyStatus = ""
    @State private var confirmKeyRemoval = false

    var body: some View {
        Page(title: "Settings", subtitle: "Shortcut, local engine, and the router used for formatting.") {
            behaviourCard
            whisperCard
            formattingCard
            Text(tr(store.settings.useDeepgramEngine
                    ? "The cloud engine is on: audio is sent to Deepgram, and the transcript text is sent once to the selected formatting provider. Each may apply its own data policy."
                    : "Audio and raw Whisper output are temporary and stay on this Mac. Only raw transcript text is sent once to the selected formatting provider, which may apply its own data policy."))
                .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onDisappear { coordinator.syncSettings() }
        .confirmationDialog(trf("Remove %@ key from Keychain?", store.settings.formattingProvider.name),
                            isPresented: $confirmKeyRemoval) {
            Button(tr("Remove key"), role: .destructive, action: removeFormattingKey)
            Button(tr("Cancel"), role: .cancel) {}
        }
    }

    private var behaviourCard: some View {
        SurfaceCard {
            SectionHeader(title: "Shortcut & behavior",
                          subtitle: "Control how dictation starts and where text goes.", icon: "command")
            Divider().overlay(Theme.hairline)
            LabeledContent(tr("Global shortcut")) {
                Picker("", selection: $store.settings.hotkeyMode) {
                    ForEach(HotkeyMode.allCases) { mode in
                        Text(tr(mode.label)).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 220)
                .onChange(of: store.settings.hotkeyMode) { coordinator.syncSettings() }
            }
            if store.settings.hotkeyMode == .fn {
                Text(tr("Fn can conflict with other apps' own shortcuts and macOS's built-in dictation or emoji picker. Switch to Control+Option if it stops triggering reliably."))
                    .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Toggle(tr("Show floating capsule"), isOn: $store.settings.showCapsule)
            Toggle(tr("Paste into the focused field"), isOn: $store.settings.pasteAutomatically)
            Text(tr("When on, DonTypeless returns focus to the app you were using and sends ⌘V. The text is always left on the clipboard as a fallback — it never opens a dialog."))
                .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            if !coordinator.pasteAccessGranted {
                AdviceStrip(kind: .warning,
                            title: "Accessibility access is off",
                            detail: "Without it macOS blocks the ⌘V keystroke, so dictations can only be copied.")
                Button(tr("Open Accessibility settings")) { coordinator.openAccessibilitySettings() }
                    .buttonStyle(GhostButtonStyle())
            }
            Picker(tr("Dictation language"), selection: $store.settings.language) {
                ForEach(["Auto", "en", "sv", "pt", "es", "de", "fr"], id: \.self) {
                    Text($0 == "Auto" ? tr("Automatic") : Self.languageName($0)).tag($0)
                }
            }
            if store.settings.language == "Auto" {
                Text(tr("Naming your language explicitly is both faster and more accurate than automatic detection."))
                    .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
            }
        }
    }

    /// Each language in its own name, so it is recognisable in any interface language.
    private static func languageName(_ code: String) -> String {
        Locale(identifier: code).localizedString(forLanguageCode: code)?.localizedCapitalized ?? code
    }

    private var whisperCard: some View {
        SurfaceCard {
            SectionHeader(title: "Local Whisper",
                          subtitle: store.settings.useDeepgramEngine
                              ? "Used as the fallback while the Deepgram cloud engine is on."
                              : "Speech-to-text runs on this Mac. Audio is not uploaded.",
                          icon: "waveform")
            Divider().overlay(Theme.hairline)
            AdviceStrip(kind: whisperStatus.ready ? .good : .warning, title: whisperStatus.title)

            if let mic = AudioInputDevice.current() {
                HStack(spacing: 8) {
                    Eyebrow(text: "Microphone")
                    Text(mic.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(trf("%d threads", LocalWhisperService.threadCount))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.textTertiary)
                }
                Text(tr("Captured through the system voice-processing chain: echo cancellation, noise suppression and automatic gain, then normalised before transcription."))
                    .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Eyebrow(text: "Recognition model")
            VStack(spacing: 0) {
                ForEach(Array(WhisperModel.catalog.enumerated()), id: \.element.id) { index, model in
                    ModelRow(model: model,
                             isInstalled: library.installed.contains(model.id),
                             isSelected: selectedModelID == model.id,
                             progress: library.progress[model.id],
                             onUse: { store.settings.whisperModelPath = WhisperModelLibrary.path(for: model) },
                             onDownload: { library.download(model) },
                             onCancel: { library.cancel(model) },
                             onDelete: { deleteModel(model) })
                    if index < WhisperModel.catalog.count - 1 {
                        Divider().overlay(Theme.hairline)
                    }
                }
            }
            .background(Theme.surfaceSunken, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.hairline))

            if let error = library.lastError {
                AdviceStrip(kind: .warning, title: "Download failed", detail: error)
            }

            Eyebrow(text: "Capture format")
            HStack(spacing: 10) {
                Picker("", selection: $store.settings.captureFormat) {
                    ForEach(CaptureFormat.allCases) { format in Text(format.title).tag(format) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 150)
                .disabled(AudioRecorder.mp3EncoderPath == nil)
                Text(tr(store.settings.captureFormat.detail))
                    .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            if AudioRecorder.mp3EncoderPath == nil {
                Text(tr("MP3 needs lame or ffmpeg installed; macOS cannot encode MP3 on its own."))
                    .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
            }

            Eyebrow(text: "Voice activity detection")
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Toggle(tr("Skip silence before transcribing"), isOn: $store.settings.useVoiceActivityDetection)
                        .disabled(!library.installed.contains(WhisperModel.vad.id))
                    Text(tr("Uses Silero VAD to drop silence and breathing, which reduces invented filler during pauses. Especially useful on a built-in microphone."))
                        .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if library.installed.contains(WhisperModel.vad.id) {
                    Button(tr("Remove")) { library.delete(WhisperModel.vad) }.buttonStyle(GhostButtonStyle())
                } else if let fraction = library.progress[WhisperModel.vad.id] {
                    Text("\(Int(fraction * 100))%")
                        .font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.amber)
                } else {
                    Button(tr("Download · 0.9 MB")) { library.download(WhisperModel.vad) }
                        .buttonStyle(GhostButtonStyle())
                }
            }

            Eyebrow(text: "Transcription engine")
            VStack(alignment: .leading, spacing: 3) {
                Toggle(tr("Use faster-whisper (CTranslate2) engine"), isOn: $store.settings.useFasterWhisperEngine)
                Text(tr("Runs locally and keeps the model in memory, which is usually faster than whisper.cpp. Needs the optional Python setup from the README. Falls back to whisper.cpp automatically if the local server can't start."))
                    .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Toggle(tr("Use Deepgram (cloud)"), isOn: $store.settings.useDeepgramEngine)
                Text(tr(DeepgramEngineService.apiKey() == nil
                     ? "No DEEPGRAM_API_KEY found. Add it to ~/.dontypeless.env — until then this falls back to whisper.cpp."
                     : "Sends your audio to Deepgram's servers. Latency stays low regardless of audio length, but it needs network and spends paid quota per dictation. Falls back to whisper.cpp on any failure. Turning this on switches off the faster-whisper engine."))
                    .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().overlay(Theme.hairline)
            HStack(spacing: 8) {
                Button(tr("Choose whisper-cli manually"), action: chooseWhisperExecutable).buttonStyle(GhostButtonStyle())
                Button(tr("Choose a model file"), action: chooseWhisperModel).buttonStyle(GhostButtonStyle())
                Spacer(minLength: 0)
            }
            if let executable = resolvedWhisperExecutable {
                PathRow(label: "Executable", value: executable)
            } else {
                Text(tr("whisper-cli is not installed or selected."))
                    .font(.system(size: 11.5)).foregroundStyle(Theme.textSecondary)
            }
        }
        .onAppear { library.refresh() }
    }

    private var selectedModelID: String? {
        guard let path = resolvedWhisperModel else { return nil }
        return (path as NSString).lastPathComponent
    }

    private func deleteModel(_ model: WhisperModel) {
        if selectedModelID == model.id { store.settings.whisperModelPath = "" }
        library.delete(model)
    }

    private var formattingCard: some View {
        SurfaceCard {
            SectionHeader(title: "Text formatting",
                          subtitle: "The router used only to clean the local transcript.",
                          icon: "text.badge.checkmark")
            Divider().overlay(Theme.hairline)
            Picker(tr("Provider"), selection: $store.settings.formattingProvider) {
                ForEach(FormattingProvider.allCases) { provider in Text(provider.name).tag(provider) }
            }
            .onChange(of: store.settings.formattingProvider) { _, _ in
                store.settings.formattingModel = ""
                formattingKey = ""
                formattingKeyStatus = ""
                catalog.reset()
            }
            HStack {
                Eyebrow(text: "Output mode")
                ModeSwitch(mode: $store.settings.outputMode)
                Spacer()
            }
            SecureField(trf("%@ API key — stored in Keychain", store.settings.formattingProvider.name), text: $formattingKey)
                .textFieldStyle(.roundedBorder)
            HStack(spacing: 8) {
                Button(tr("Save or update key")) { saveFormattingKey() }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(formattingKey.isEmpty)
                Menu {
                    Button(tr("Import legacy key…"), action: importLegacyKey)
                    Button(tr("Remove current key…"), role: .destructive) { confirmKeyRemoval = true }
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).frame(width: 22)
                    .help(tr("Keychain actions"))
                Text(tr(formattingKeyStatus)).font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                Spacer()
                if catalog.state == .loading { ProgressView().controlSize(.small) }
                Button(tr("Update catalog")) { Task { await refreshCatalog() } }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(catalog.state == .loading)
            }
            catalogContent
            TextField(tr("Selected model ID"), text: $store.settings.formattingModel)
                .textFieldStyle(.roundedBorder)

            if let warning = ModelAdvisor.warning(for: store.settings.formattingModel) {
                AdviceStrip(kind: .warning, title: warning.title, detail: warning.detail)
                VStack(alignment: .leading, spacing: 7) {
                    Eyebrow(text: "Known-good chat models")
                    FlowRow(items: ModelAdvisor.suggestions) { id in
                        Button(id) { store.settings.formattingModel = id }
                            .buttonStyle(GhostButtonStyle())
                    }
                    Text(tr("Confirm availability with “Update catalog” for your provider."))
                        .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                }
            }
            if !store.settings.formattingModel.isEmpty,
               !catalog.models.isEmpty,
               !catalog.models.contains(where: { $0.id == store.settings.formattingModel }) {
                AdviceStrip(kind: .info,
                            title: "Model ID is not in the current catalog",
                            detail: "You can keep it or choose another model above.")
            }
        }
    }

    // MARK: helpers

    private var modelQuality: LocalWhisperService.ModelQuality {
        LocalWhisperService.quality(ofModelPath: resolvedWhisperModel)
    }
    private var resolvedWhisperExecutable: String? {
        LocalWhisperService.resolvedExecutablePath(configuredPath: store.settings.whisperExecutablePath)
    }
    private var resolvedWhisperModel: String? {
        LocalWhisperService.resolvedModelPath(configuredPath: store.settings.whisperModelPath)
    }
    private var whisperStatus: (title: String, ready: Bool) {
        guard let executable = resolvedWhisperExecutable,
              FileManager.default.isExecutableFile(atPath: executable) else {
            return ("whisper-cli required", false)
        }
        guard let modelPath = resolvedWhisperModel,
              FileManager.default.fileExists(atPath: modelPath) else {
            return ("Whisper model required", false)
        }
        return ("Local Whisper ready", true)
    }

    @ViewBuilder private var catalogContent: some View {
        switch catalog.state {
        case .idle:
            Text(tr("Save the provider key, then update the catalog."))
                .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
        case .loading:
            Text(tr("Loading models…")).font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
        case .failed(let message):
            AdviceStrip(kind: .warning, title: message)
        case .loaded where catalog.models.isEmpty:
            AdviceStrip(kind: .info, title: "No models found",
                        detail: "The provider returned an empty catalog.")
        case .loaded:
            Picker(tr("Default model"), selection: $store.settings.formattingModel) {
                if !catalog.freeModels.isEmpty {
                    Section(tr("Free")) {
                        ForEach(catalog.freeModels) { model in Text("\(model.name) — \(tr("Free"))").tag(model.id) }
                    }
                }
                if !catalog.paidModels.isEmpty {
                    Section(tr("Paid")) {
                        ForEach(catalog.paidModels) { model in
                            Text("\(model.name) — \(model.priceDescription)").tag(model.id)
                        }
                    }
                }
            }
        }
    }

    private func saveFormattingKey() {
        do {
            try KeychainStore.saveFormattingKey(formattingKey, for: store.settings.formattingProvider)
            formattingKey = ""
            formattingKeyStatus = "Saved securely in Keychain."
        } catch { formattingKeyStatus = error.localizedDescription }
    }

    private func importLegacyKey() {
        do {
            let imported = try KeychainStore.importLegacyFormattingKey(for: store.settings.formattingProvider)
            formattingKeyStatus = imported ? "Legacy key copied to DonTypeless Keychain service." : "No legacy key found."
        } catch { formattingKeyStatus = error.localizedDescription }
    }

    private func removeFormattingKey() {
        do {
            try KeychainStore.removeFormattingKey(for: store.settings.formattingProvider)
            formattingKey = ""
            formattingKeyStatus = "Key removed from Keychain."
        } catch { formattingKeyStatus = error.localizedDescription }
    }

    private func refreshCatalog() async {
        var selection = store.settings.formattingModel
        await catalog.refresh(provider: store.settings.formattingProvider, selectedModel: &selection)
        store.settings.formattingModel = selection
    }

    private func chooseWhisperExecutable() {
        let panel = NSOpenPanel()
        panel.title = tr("Choose whisper-cli")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            store.settings.whisperExecutablePath = url.path
        }
    }

    private func chooseWhisperModel() {
        let panel = NSOpenPanel()
        panel.title = tr("Choose a GGML Whisper model")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.data]
        if panel.runModal() == .OK, let url = panel.url {
            store.settings.whisperModelPath = url.path
        }
    }

    private func openURL(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }
}

/// One recognition model: state, size, and the single action that applies to it.
private struct ModelRow: View {
    let model: WhisperModel
    let isInstalled: Bool
    let isSelected: Bool
    let progress: Double?
    let onUse: () -> Void
    let onDownload: () -> Void
    let onCancel: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 11) {
            Image(systemName: isSelected ? "largecircle.fill.circle" : (isInstalled ? "circle" : "circle.dotted"))
                .font(.system(size: 14))
                .foregroundStyle(isSelected ? Theme.amber : Theme.textTertiary)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(model.name)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.sizeText)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Theme.textTertiary)
                    if isSelected {
                        Text(tr("IN USE"))
                            .font(.system(size: 9, weight: .bold)).tracking(0.8)
                            .foregroundStyle(Theme.inkDeep)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Theme.amberGradient, in: Capsule())
                    }
                }
                Text(tr(model.summary))
                    .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            action
        }
        .padding(.horizontal, 13).padding(.vertical, 11)
        .background(isSelected ? Theme.amber.opacity(0.07) : .clear)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var action: some View {
        if let progress {
            HStack(spacing: 8) {
                ProgressView(value: progress).progressViewStyle(.linear).frame(width: 74)
                Text("\(Int(progress * 100))%")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Theme.amber).frame(width: 34, alignment: .trailing)
                Button(tr("Cancel"), action: onCancel).buttonStyle(GhostButtonStyle(destructive: true))
            }
        } else if isSelected {
            Button(tr("Remove"), action: onDelete).buttonStyle(GhostButtonStyle(destructive: true))
        } else if isInstalled {
            HStack(spacing: 6) {
                Button(tr("Use"), action: onUse).buttonStyle(GhostButtonStyle())
                Button(tr("Remove"), action: onDelete).buttonStyle(GhostButtonStyle(destructive: true))
            }
        } else {
            Button(tr("Download"), action: onDownload).buttonStyle(GhostButtonStyle())
        }
    }
}

private struct PathRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack(spacing: 8) {
            Text(tr(label)).font(.system(size: 11)).foregroundStyle(Theme.textTertiary).frame(width: 78, alignment: .leading)
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1).truncationMode(.middle)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surfaceSunken, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Simple wrapping row for chip-style buttons.
private struct FlowRow<Item: Hashable, Content: View>: View {
    let items: [Item]
    @ViewBuilder let content: (Item) -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { start in
                HStack(spacing: 6) {
                    ForEach(items[start..<min(start + 2, items.count)], id: \.self) { content($0) }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}
