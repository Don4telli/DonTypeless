import AppKit
import Combine
import Foundation
import OSLog

@MainActor
final class DictationCoordinator: ObservableObject {
    @Published private(set) var state: CaptureState = .idle
    @Published private(set) var statusMessage = "Ready"
    @Published private(set) var lastError: String?
    @Published private(set) var processingPhase: ProcessingPhase?
    @Published private(set) var elapsedSeconds: TimeInterval = 0
    @Published private(set) var lastMetrics: PipelineMetrics?
    @Published private(set) var activeOutputMode = OutputMode.format
    @Published private(set) var lastDelivery: DeliveryOutcome?
    @Published private(set) var lastGuardRejection: FormattedOutputGuard.Rejection?
    @Published private(set) var pasteAccessGranted = false

    let recorder = AudioRecorder()
    private let store: LocalStore
    private let service: TranscriptionProviding
    private let pasteService = PasteService()
    private let focusTracker = FocusTracker()
    private var noticeTask: Task<Void, Never>?
    private let fnMonitor = GlobalFnMonitor()
    private var escMonitor: Any?
    private var escLocalMonitor: Any?
    private var capsule: CapsulePanelController?
    private var processingTask: Task<Void, Never>?
    private var elapsedTask: Task<Void, Never>?
    private var phaseStartedAt = ProcessInfo.processInfo.systemUptime
    private var processingID: UUID?
    private let performanceLogger = Logger(subsystem: "com.donflow.dontypeless", category: "performance")

    var audioLevel: Float { previewLevel ?? recorder.level }
    @Published private(set) var previewLevel: Float?
    private var previewTask: Task<Void, Never>?

    /// Shows the floating capsule with simulated audio so its appearance can be
    /// reviewed without recording. Enabled by DONTYPELESS_CAPSULE_PREVIEW=1.
    func startCapsulePreview() {
        state = .recording
        statusMessage = "Capsule preview"
        startElapsedClock()
        if capsule == nil { capsule = CapsulePanelController(coordinator: self) }
        capsule?.show()
        previewTask?.cancel()
        previewTask = Task { [weak self] in
            var step = 0.0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(70))
                guard let self, !Task.isCancelled else { return }
                step += 0.25
                self.previewLevel = Float(0.35 + 0.45 * abs(sin(step)))
            }
        }
    }

    init(store: LocalStore, service: TranscriptionProviding = DictationProcessingService()) {
        self.store = store
        self.service = service
        recorder.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        // Accessibility can be granted while the app is running; re-check on activation
        // so the warning clears itself instead of showing stale state.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPasteAccess() }
        }
        fnMonitor.onPress = { [weak self] in self?.toggle() }
        fnMonitor.onLongPress = { [weak self] in self?.showShortcutGuide() }
        fnMonitor.start()
        // Escape cancels an in-progress recording, same as clicking away from
        // a modal — but only while actually recording, so it never eats an
        // Escape meant for whatever app the user is dictating into once
        // processing/paste has already taken over. Needs both a global and a
        // local monitor: global misses key events while DonTypeless's own
        // window (capsule/dashboard) has focus.
        escMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return }
            Task { @MainActor in
                guard let self, self.state == .recording else { return }
                self.cancel()
            }
        }
        escLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }
            guard let self, self.state == .recording else { return event }
            self.cancel()
            return nil
        }
    }

    deinit {
        if let escMonitor { NSEvent.removeMonitor(escMonitor) }
        if let escLocalMonitor { NSEvent.removeMonitor(escLocalMonitor) }
    }

    private var cancellables: Set<AnyCancellable> = []

    func syncSettings() {
        fnMonitor.holdDuration = store.settings.fnHoldDuration
        fnMonitor.mode = store.settings.hotkeyMode
        refreshPasteAccess()
    }

    func refreshPasteAccess() {
        let trusted = pasteService.isTrusted
        if pasteAccessGranted != trusted { pasteAccessGranted = trusted }
    }

    func toggle() {
        switch state {
        case .idle, .failed: Task { await start() }
        case .recording: confirm()
        case .processing: break
        }
    }

    func start() async {
        lastError = nil
        noticeTask?.cancel()
        lastDelivery = nil
        lastGuardRejection = nil
        guard await recorder.requestPermission() else {
            fail("Microphone access is required. Enable it in System Settings → Privacy & Security → Microphone.")
            return
        }
        do {
            try recorder.start()
            state = .recording
            statusMessage = "Recording"
            activeOutputMode = store.settings.outputMode
            processingPhase = nil
            startElapsedClock()
            if store.settings.showCapsule {
                if capsule == nil { capsule = CapsulePanelController(coordinator: self) }
                capsule?.show()
            }
        } catch { fail(error.localizedDescription) }
    }

    func confirm() {
        let runStart = ProcessInfo.processInfo.systemUptime
        let preparationStart = runStart
        guard state == .recording, let audioURL = recorder.stop(format: store.settings.captureFormat) else { return }
        state = .processing
        updatePhase(.transcribing)
        capsule?.show()
        let settings = store.settings
        activeOutputMode = settings.outputMode
        let dictionary = store.dictionary
        let identifier = UUID()
        processingID = identifier
        let preparationDuration = ProcessInfo.processInfo.systemUptime - preparationStart
        processingTask = Task { [weak self] in
            guard let self else { return }
            defer { recorder.deleteTemporaryAudio() }
            do {
                let result = try await service.transcribeAndFormat(
                    audioURL: audioURL,
                    settings: settings,
                    dictionary: dictionary
                ) { [weak self] phase in
                    guard let self, self.processingID == identifier else { return }
                    self.updatePhase(phase)
                }
                try Task.checkCancellation()
                guard processingID == identifier else { return }
                lastGuardRejection = result.guardRejection
                updatePhase(.delivering)
                let deliveryStart = ProcessInfo.processInfo.systemUptime
                await deliver(result.text, seconds: ProcessInfo.processInfo.systemUptime - runStart)
                let metrics = PipelineMetrics(
                    preparation: preparationDuration,
                    transcription: result.transcriptionDuration,
                    formatting: result.formattingDuration,
                    delivery: ProcessInfo.processInfo.systemUptime - deliveryStart,
                    spokenSeconds: recorder.capturedSeconds > 0 ? recorder.capturedSeconds : nil
                )
                lastMetrics = metrics
                log(metrics)
                finishProcessing(identifier: identifier)
            } catch is CancellationError {
                guard processingID == identifier else { return }
                statusMessage = "Cancelled"
                finishProcessing(identifier: identifier)
            } catch {
                guard processingID == identifier else { return }
                if Task.isCancelled {
                    statusMessage = "Cancelled"
                    finishProcessing(identifier: identifier)
                } else {
                    fail(error.localizedDescription)
                }
            }
        }
    }

    func cancel() {
        processingTask?.cancel()
        processingTask = nil
        processingID = nil
        recorder.cancel()
        noticeTask?.cancel()
        lastDelivery = nil
        capsule?.hide()
        state = .idle
        statusMessage = "Cancelled"
        processingPhase = nil
        stopElapsedClock()
    }

    func requestAccessibilityPermission() { pasteService.requestAccessibilityPermission() }

    private func deliver(_ text: String, seconds: Double? = nil) async {
        let run = runMetadata(seconds: seconds)
        guard store.settings.pasteAutomatically else {
            pasteService.copy(text)
            record(text, run)
            finishDelivery(.copiedManual)
            return
        }
        let outcome = await pasteService.paste(text, restoring: focusTracker.lastExternalApp)
        record(text, run)
        switch outcome {
        case .pasted:
            pasteAccessGranted = true
            finishDelivery(.pasted)
        case .needsAccessibility:
            pasteAccessGranted = false
            finishDelivery(.needsAccessibility)
        case .noTextDestination, .eventFailed:
            finishDelivery(.copiedManual)
        }
    }

    private struct RunMetadata {
        let seconds: Double?
        let spokenSeconds: Double?
        let whisperModel: String?
        let formattingModel: String?
        let captureFormat: String
    }

    private func runMetadata(seconds: Double?) -> RunMetadata {
        // Report the engine that actually ran (same priority the router
        // uses), not always the whisper.cpp GGML path — otherwise history
        // claims "small" whisper.cpp even on a run that went to Deepgram or
        // the faster-whisper sidecar, which is exactly the confusion that
        // made it impossible to tell which engine handled which dictation.
        let engineLabel: String
        if store.settings.useDeepgramEngine {
            engineLabel = "Deepgram (cloud)"
        } else if store.settings.useFasterWhisperEngine {
            engineLabel = "faster-whisper"
        } else {
            let modelPath = LocalWhisperService.resolvedModelPath(configuredPath: store.settings.whisperModelPath)
            engineLabel = modelPath.map { ($0 as NSString).lastPathComponent } ?? "whisper.cpp"
        }
        // Fala Crua never calls the formatter — attributing gpt-4o-mini (or
        // whatever provider model is configured) to a run that skipped it
        // entirely was misleading in history/metrics.
        let formattingModel = store.settings.outputMode.skipsFormatting
            ? nil
            : (store.settings.formattingModel.isEmpty ? nil : store.settings.formattingModel)
        return RunMetadata(
            seconds: seconds,
            spokenSeconds: recorder.capturedSeconds > 0 ? recorder.capturedSeconds : nil,
            whisperModel: engineLabel,
            formattingModel: formattingModel,
            captureFormat: store.settings.captureFormat.title
        )
    }

    private func record(_ text: String, _ run: RunMetadata) {
        store.addTranscript(text,
                            seconds: run.seconds,
                            spokenSeconds: run.spokenSeconds,
                            whisperModel: run.whisperModel,
                            formattingModel: run.formattingModel,
                            captureFormat: run.captureFormat)
    }

    /// Shows a short, non-activating capsule notice instead of a modal alert.
    private func finishDelivery(_ outcome: DeliveryOutcome) {
        lastDelivery = outcome
        statusMessage = outcome.statusMessage
        state = .idle
        if store.settings.showCapsule {
            // The capsule has stayed on screen since recording started —
            // it should just resize into the delivery status, not be torn
            // down and recreated as a second, disconnected popup.
            if capsule == nil {
                capsule = CapsulePanelController(coordinator: self)
                capsule?.show()
            }
        } else {
            capsule?.hide()
        }
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(outcome.noticeDuration))
            guard !Task.isCancelled, let self else { return }
            self.capsule?.hide()
            self.lastDelivery = nil
        }
    }

    func openAccessibilitySettings() {
        pasteService.requestAccessibilityPermission()
        pasteAccessGranted = pasteService.isTrusted
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    private func fail(_ message: String) {
        recorder.deleteTemporaryAudio()
        noticeTask?.cancel()
        lastDelivery = nil
        capsule?.hide()
        state = .failed(message)
        lastError = message
        statusMessage = "Needs attention"
        processingPhase = nil
        processingTask = nil
        processingID = nil
        stopElapsedClock()
    }

    private func showShortcutGuide() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = tr("Quick guide")
        alert.informativeText = tr("Press the shortcut to start recording. Press it again or use ✓ to transcribe. Use × or Esc to cancel. Hold it to show this guide. DonTypeless never presses Return or sends your text.")
        alert.addButton(withTitle: tr("Got it"))
        alert.runModal()
    }

    private func updatePhase(_ phase: ProcessingPhase) {
        guard processingPhase != phase else { return }
        processingPhase = phase
        statusMessage = phase.title
        phaseStartedAt = ProcessInfo.processInfo.systemUptime
        elapsedSeconds = 0
        startElapsedClock(resetStart: false)
    }

    private func startElapsedClock(resetStart: Bool = true) {
        elapsedTask?.cancel()
        if resetStart { phaseStartedAt = ProcessInfo.processInfo.systemUptime }
        elapsedSeconds = 0
        elapsedTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self else { return }
                self.elapsedSeconds = ProcessInfo.processInfo.systemUptime - self.phaseStartedAt
            }
        }
    }

    private func stopElapsedClock() {
        elapsedTask?.cancel()
        elapsedTask = nil
    }

    private func finishProcessing(identifier: UUID) {
        guard processingID == identifier else { return }
        processingID = nil
        processingTask = nil
        processingPhase = nil
        stopElapsedClock()
    }

    private func log(_ metrics: PipelineMetrics) {
        performanceLogger.info("pipeline_ms preparation=\(metrics.preparation * 1000, privacy: .public) transcription=\(metrics.transcription * 1000, privacy: .public) formatting=\(metrics.formatting * 1000, privacy: .public) delivery=\(metrics.delivery * 1000, privacy: .public) total=\(metrics.total * 1000, privacy: .public)")
    }
}
