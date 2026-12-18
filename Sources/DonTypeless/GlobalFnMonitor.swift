import AppKit

@MainActor
final class GlobalFnMonitor {
    var onPress: (() -> Void)?
    var onLongPress: (() -> Void)?
    var onRelease: (() -> Void)?
    var holdDuration: TimeInterval = 0.75
    /// Which combo counts as "the hotkey". Fn alone conflicts with several
    /// apps' own shortcuts and macOS's built-in dictation/emoji picker, so
    /// Control+Option is offered as a conflict-free alternative.
    var mode: HotkeyMode = .fn {
        didSet { pressed = false; holdTask?.cancel() }
    }

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var pressed = false
    private var holdTask: Task<Void, Never>?

    func start() {
        stop()
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in self?.handle(event) }
            return event
        }
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        holdTask?.cancel()
    }

    private func handle(_ event: NSEvent) {
        let isDown: Bool
        switch mode {
        case .fn:
            guard event.keyCode == 63 else { return }
            isDown = event.modifierFlags.contains(.function)
        case .controlOption:
            // Only these two modifiers matter; ignore flagsChanged noise from
            // Shift/Cmd/Fn so releasing an unrelated key doesn't cancel a
            // Control+Option hold already in progress.
            let relevant = event.modifierFlags.intersection([.control, .option])
            isDown = relevant == [.control, .option]
        }
        if isDown && !pressed {
            pressed = true
            onPress?()
            holdTask?.cancel()
            holdTask = Task { [weak self] in
                guard let self else { return }
                try? await Task.sleep(for: .seconds(self.holdDuration))
                guard !Task.isCancelled, self.pressed else { return }
                self.onLongPress?()
            }
        } else if !isDown && pressed {
            pressed = false
            holdTask?.cancel()
            onRelease?()
        }
    }
}
