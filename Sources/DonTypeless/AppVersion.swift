import Foundation

/// Reads the app's version for on-screen display, so a running instance can
/// always be identified against what's installed vs. what's on the desktop.
///
/// Falls back to a hardcoded literal (kept in sync with Resources/Info.plist)
/// when running outside a real .app bundle — e.g. `swift run`, where
/// Bundle.main has no CFBundleShortVersionString.
enum AppVersion {
    /// Keep this in sync with CFBundleShortVersionString in Resources/Info.plist.
    private static let fallback = "0.11.4"

    static var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? fallback
    }

    /// "v0.2.0" — shown small in the sidebar footer, professional-looking.
    static var displayString: String { "v\(shortVersion)" }
}
