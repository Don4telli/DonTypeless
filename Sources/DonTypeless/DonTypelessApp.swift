import AppKit
import Combine
import SwiftUI

@main
struct DonTypelessApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            DashboardView(model: appDelegate.model)
                .frame(minWidth: 860, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1060, height: 760)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.coordinator.syncSettings()
        NSApp.setActivationPolicy(.regular)
        enlargeUndersizedWindow()
        if ProcessInfo.processInfo.environment["DONTYPELESS_CAPSULE_PREVIEW"] == "1" {
            model.coordinator.startCapsulePreview()
        }
        if let mode = ProcessInfo.processInfo.environment["DONTYPELESS_KEYCHAIN_SELFTEST"] {
            if mode == "probe" {
                print("KEYCHAIN_SELFTEST: " + KeychainStore.probeStoredKey(for: model.store.settings.formattingProvider))
                NSApp.terminate(nil)
                return
            }
            let withACL = !mode.hasSuffix("-noacl")
            let write = mode.hasPrefix("write")
            print("KEYCHAIN_SELFTEST: " + KeychainStore.selfTest(write: write, withACL: withACL))
            NSApp.terminate(nil)
        }
    }

    /// SwiftUI restores whatever frame was last used, which can be smaller than the
    /// layout needs. Grow it once, without shrinking a window the user made larger.
    private func enlargeUndersizedWindow() {
        guard let window = NSApp.windows.first else { return }
        let minimum = NSSize(width: 1060, height: 760)
        let current = window.frame.size
        guard current.width < minimum.width || current.height < minimum.height else { return }
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        let target = NSSize(width: min(max(current.width, minimum.width), visible.width),
                            height: min(max(current.height, minimum.height), visible.height))
        var frame = window.frame
        frame.origin.y -= target.height - frame.height
        frame.size = target
        window.setFrame(frame, display: true)
        window.center()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@MainActor
final class AppModel: ObservableObject {
    let store: LocalStore
    let coordinator: DictationCoordinator

    init() {
        let store = LocalStore()
        self.store = store
        coordinator = DictationCoordinator(store: store)
    }
}
