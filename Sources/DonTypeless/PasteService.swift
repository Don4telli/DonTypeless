import AppKit
import ApplicationServices
import OSLog

/// Tracks the last non-DonTypeless application so dictation can return focus there.
@MainActor
final class FocusTracker {
    private(set) var lastExternalApp: NSRunningApplication?
    private var observer: NSObjectProtocol?

    init() {
        lastExternalApp = NSWorkspace.shared.frontmostApplication.flatMap { Self.external($0) }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self, let app, let external = Self.external(app) else { return }
                self.lastExternalApp = external
            }
        }
    }

    deinit {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }

    private static func external(_ app: NSRunningApplication) -> NSRunningApplication? {
        app.bundleIdentifier == Bundle.main.bundleIdentifier ? nil : app
    }
}

@MainActor
struct PasteService {
    enum Outcome: Equatable {
        case pasted
        case needsAccessibility
        case noTextDestination
        case eventFailed
    }

    private let log = Logger(subsystem: "com.donflow.dontypeless", category: "paste")

    var isTrusted: Bool { AXIsProcessTrusted() }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    /// Returns focus to `target`, then pastes into the focused text field.
    /// The text is always left on the pasteboard so a manual Cmd+V still works.
    func paste(_ text: String, restoring target: NSRunningApplication?) async -> Outcome {
        copy(text)
        guard AXIsProcessTrusted() else {
            log.error("paste blocked: Accessibility not trusted")
            return .needsAccessibility
        }
        await restoreFocus(to: target)
        let frontApp = NSWorkspace.shared.frontmostApplication
        log.info("paste target app=\(frontApp?.bundleIdentifier ?? "nil", privacy: .public) requestedTarget=\(target?.bundleIdentifier ?? "nil", privacy: .public)")
        let (accepts, role) = await focusAcceptsTextWithRetry(pid: frontApp?.processIdentifier)
        guard accepts else {
            // "no focused element" means the AX API structurally could not
            // find anything to classify — not that it found a concrete
            // non-editable control (e.g. AXStaticText). Several terminal-like
            // Electron apps (confirmed via logged AXError codes: -25205
            // AttributeUnsupported, -25208 NotImplemented, -25212 NoValue)
            // never expose a focused element via Accessibility at all, even
            // though a real caret is on screen and typing works fine. In
            // that specific case, still attempt the paste — it is a no-op at
            // worst, and the only way to make paste ever work in those apps.
            if role == "no focused element" {
                log.info("paste: no AX focus signal from app=\(frontApp?.bundleIdentifier ?? "nil", privacy: .public); attempting best-effort Cmd+V anyway")
                try? await Task.sleep(for: .milliseconds(60))
                let sent = sendCommandV()
                log.info("paste best-effort keystroke sent=\(sent, privacy: .public)")
                return sent ? .pasted : .eventFailed
            }
            log.error("paste aborted: app=\(frontApp?.bundleIdentifier ?? "nil", privacy: .public) focused element role=\(role, privacy: .public) is not recognised as editable")
            return .noTextDestination
        }
        // Give the pasteboard and the newly focused app a moment to settle.
        try? await Task.sleep(for: .milliseconds(60))
        let sent = sendCommandV()
        log.info("paste keystroke sent=\(sent, privacy: .public) role=\(role, privacy: .public)")
        return sent ? .pasted : .eventFailed
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: - Focus

    private func restoreFocus(to target: NSRunningApplication?) async {
        guard let target, !target.isTerminated else {
            log.info("restoreFocus skipped: no remembered external app")
            return
        }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier { return }
        target.activate(options: [])
        // Poll instead of a fixed sleep so fast apps do not pay a latency penalty.
        for _ in 0..<24 {
            try? await Task.sleep(for: .milliseconds(25))
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier { return }
        }
        log.error("restoreFocus timed out after 600ms activating \(target.bundleIdentifier ?? "?", privacy: .public)")
    }

    /// Permissive editable-field detection: native roles, settable values, and the
    /// text-range attributes that web/Electron editors expose instead of AXTextField.
    /// Returns the role string too so callers can log exactly what was focused
    /// when a paste gets rejected — "it silently failed" isn't debuggable, but
    /// "focused role was AXStaticText" is.
    ///
    /// Retries for up to ~250ms: Electron/Chromium apps (Cursor, Claude Code,
    /// browsers) can take a beat after being reactivated before their
    /// accessibility tree is queryable, so a single immediate lookup after
    /// `restoreFocus` often finds nothing yet even though the caret really is
    /// blinking on screen.
    private func focusAcceptsTextWithRetry(pid: pid_t?) async -> (accepts: Bool, role: String) {
        var last = (accepts: false, role: "no focused element")
        for attempt in 0..<5 {
            last = focusAcceptsTextDiagnostic(pid: pid)
            if last.accepts { return last }
            if attempt < 4 { try? await Task.sleep(for: .milliseconds(50)) }
        }
        return last
    }

    /// Looks up the focused UI element system-wide first (works for native
    /// Cocoa apps), and falls back to asking the frontmost app's own
    /// AXUIElement for its focused element when the system-wide element
    /// can't resolve one — the fallback is what actually finds the caret in
    /// most Electron/Chromium apps.
    private func focusAcceptsTextDiagnostic(pid: pid_t?) -> (accepts: Bool, role: String) {
        if let element = focusedElement(system: true) {
            let result = classify(element)
            if result.accepts { return result }
        }
        if let pid {
            enableEnhancedAccessibility(pid: pid)
            if let element = focusedElement(system: false, pid: pid) {
                return classify(element)
            }
        }
        return (false, "no focused element")
    }

    /// Electron/Chromium apps (Codex, Claude Desktop, most browsers) leave
    /// their accessibility tree mostly empty until an assistive-technology
    /// client explicitly asks for the full tree — otherwise
    /// AXFocusedUIElement comes back empty even while a real caret is
    /// blinking on screen. Setting this undocumented-but-widely-relied-on
    /// attribute on the app element is Chromium's own opt-in switch for that
    /// ("AXManualAccessibility" on some versions, "AXEnhancedUserInterface"
    /// on others — both are tried since we can't detect which build is
    /// running). Safe to call every time; Chromium no-ops if already on.
    private func enableEnhancedAccessibility(pid: pid_t) {
        let appElement = AXUIElementCreateApplication(pid)
        let manual = AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let enhanced = AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        log.info("enableEnhancedAccessibility pid=\(pid, privacy: .public) manual=\(manual.rawValue, privacy: .public) enhanced=\(enhanced.rawValue, privacy: .public)")
    }

    private func focusedElement(system: Bool, pid: pid_t? = nil) -> AXUIElement? {
        let root: AXUIElement
        if system {
            root = AXUIElementCreateSystemWide()
        } else if let pid {
            root = AXUIElementCreateApplication(pid)
        } else {
            return nil
        }
        var focused: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &focused)
        if !system {
            log.info("focusedElement(app) pid=\(pid ?? -1, privacy: .public) status=\(status.rawValue, privacy: .public)")
        }
        guard status == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        return (focused as! AXUIElement)
    }

    private func classify(_ element: AXUIElement) -> (accepts: Bool, role: String) {
        var roleValue: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleValue)
        let role = (roleValue as? String) ?? "unknown"
        if Self.editableRoles.contains(role) { return (true, role) }

        var settable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) == .success,
           settable.boolValue { return (true, role) }

        // Chrome, Electron, and rich-text editors report a selection range on editable content.
        var names: CFArray?
        if AXUIElementCopyAttributeNames(element, &names) == .success,
           let attributes = names as? [String] {
            if attributes.contains(kAXSelectedTextRangeAttribute as String) { return (true, role) }
            if attributes.contains(kAXInsertionPointLineNumberAttribute as String) { return (true, role) }
        }
        var focusedRange: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &focusedRange) == .success {
            return (true, role)
        }

        // Some Electron/Chromium windows report the whole AXWindow as
        // "focused" instead of the actual editable node inside their webview
        // (Codex CLI's Electron shell does this). Walking down through
        // AXFocusedUIElement/AXFocusedWindow-style children a few levels
        // finds the real caret in those cases instead of giving up at the
        // window boundary.
        if role == "AXWindow" || role == "AXGroup" || role == "AXScrollArea" {
            if let childResult = searchDescendantsForEditable(element, depth: 0) { return childResult }
        }
        return (false, role)
    }

    private func searchDescendantsForEditable(_ element: AXUIElement, depth: Int) -> (accepts: Bool, role: String)? {
        guard depth < 4 else { return nil }
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement] else { return nil }
        for child in children {
            let result = classify(child)
            if result.accepts { return result }
        }
        return nil
    }

    private static let editableRoles: Set<String> = [
        kAXTextFieldRole as String,
        kAXTextAreaRole as String,
        kAXComboBoxRole as String,
        kAXSearchFieldSubrole as String,
        "AXWebArea",
        "AXSecureTextField"
    ]

    // MARK: - Keystroke

    private func sendCommandV() -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: false) else { return false }
        // Clear any modifier the user may still be holding (Fn) before injecting Cmd+V.
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }
}
