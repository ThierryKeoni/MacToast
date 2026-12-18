import Combine
import SwiftUI
import AppKit
import UserNotifications

// ─────────────────────────────────────────────────────────────────────────────
// MacToastApp.swift — MacToast 1.0.1
// Minimum: macOS 11 Big Sur · Universal (Apple Silicon + Intel)
// Copyright © 2026 Thierry Keoni
// ─────────────────────────────────────────────────────────────────────────────

@main
struct MacToastApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                // windowResizability needs macOS 13, so pin the size this way.
                .fixedSize()
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        AppModel.shared.applyHotkeySetting()
        AppModel.shared.refreshWindows()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        ScriptRunner.shared.stopAll()
    }

    // Show our notifications even while MacToast is the frontmost app.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
