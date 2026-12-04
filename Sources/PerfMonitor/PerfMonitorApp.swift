import AppKit
import SwiftUI

@main
struct PerfMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    // A plain `let` rather than `@State`: SwiftUI's macro plugins ship only with full
    // Xcode, not the Command Line Tools. The App struct is created once, so this is safe,
    // and @Observable tracking works without @State.
    private let store = MetricsStore()

    init() {
        Snapshot.runIfRequested()
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(store: store)
        } label: {
            Text(store.menuBarTitle)
                .monospacedDigit()
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu-bar only, even when launched via `swift run` (no Info.plist / LSUIElement).
        NSApp.setActivationPolicy(.accessory)
    }
}
