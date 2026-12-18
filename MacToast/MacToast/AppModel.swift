import Combine
import SwiftUI
import AppKit
import Carbon.HIToolbox

// ─────────────────────────────────────────────────────────────────────────────
// AppModel.swift — state shared by all tabs and the global hotkeys.
// ─────────────────────────────────────────────────────────────────────────────

final class AppModel: ObservableObject {
    static let shared = AppModel()

    // Windows
    @Published var windows: [WindowInfo] = []
    @Published var selectedWindowID: Int? = nil

    // Capture status
    @Published var status = "Select a window, then capture."
    @Published var busy = false
    @Published var lastOK = false
    @Published var lastURL: URL? = nil
    @Published var lastPreview: NSImage? = nil
    @Published var screenRecordingGranted = ScreenshotEngine.hasScreenRecordingPermission
    @Published var accessibilityGranted = ScreenshotEngine.hasAccessibility

    // Settings (saved between launches)
    @Published var saveFolder: URL {
        didSet { UserDefaults.standard.set(saveFolder.path, forKey: "saveFolder") }
    }
    @Published var scriptsFolder: URL {
        didSet { UserDefaults.standard.set(scriptsFolder.path, forKey: "scriptsFolder") }
    }
    @Published var globalHotkeys: Bool {
        didSet { UserDefaults.standard.set(globalHotkeys, forKey: "globalHotkeys"); applyHotkeySetting() }
    }
    @Published var playSound: Bool {
        didSet { UserDefaults.standard.set(playSound, forKey: "playSound") }
    }

    private init() {
        let fm = FileManager.default
        let d = UserDefaults.standard
        let pictures = fm.urls(for: .picturesDirectory, in: .userDomainMask)[0].appendingPathComponent("MacToast")
        let desktop  = fm.urls(for: .desktopDirectory, in: .userDomainMask)[0].appendingPathComponent("Scripts")
        saveFolder    = d.string(forKey: "saveFolder").map { URL(fileURLWithPath: $0) } ?? pictures
        scriptsFolder = d.string(forKey: "scriptsFolder").map { URL(fileURLWithPath: $0) } ?? desktop
        globalHotkeys = d.object(forKey: "globalHotkeys") as? Bool ?? true
        playSound     = d.object(forKey: "playSound") as? Bool ?? true
    }

    var selectedWindow: WindowInfo? {
        guard let id = selectedWindowID else { return nil }
        return windows.first { $0.id == id } ?? ScreenshotEngine.windowInfo(id: id)
    }

    // MARK: Windows

    func refreshWindows() {
        let fresh = ScreenshotEngine.listWindows()
        if fresh != windows { windows = fresh }
        refreshPermissions()
    }

    func refreshPermissions() {
        let sr = ScreenshotEngine.hasScreenRecordingPermission
        if sr != screenRecordingGranted { screenRecordingGranted = sr }
        let ax = ScreenshotEngine.hasAccessibility
        if ax != accessibilityGranted { accessibilityGranted = ax }
    }

    /// After a script starts: pick the first window that wasn't there before
    /// (usually the error dialog) so it can be captured right away.
    func watchForNewWindow(existing: Set<Int>, bringToFront: Bool, timeout: TimeInterval = 6) {
        let start = Date()
        func poll() {
            let now = ScreenshotEngine.listWindows()
            if let new = now.first(where: { !existing.contains($0.id) }) {
                windows = now
                selectedWindowID = new.id
                status = "Selected new window: \(new.ownerName)\(new.name.isEmpty ? "" : " – \(new.name)")"
                lastOK = true
                if bringToFront, let app = NSRunningApplication(processIdentifier: new.pid) {
                    if #available(macOS 14.0, *) { NSApp.yieldActivation(to: app); app.activate(options: []) }
                    else { app.activate(options: [.activateIgnoringOtherApps]) }
                }
                return
            }
            if Date().timeIntervalSince(start) < timeout {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: poll)
            }
        }
        poll()
    }

    // MARK: Hotkeys
    // ⌃B active · ⌃⇧B inactive · ⌃⌥C both · ⌃⌥⌘C both without shadow

    func applyHotkeySetting() {
        let hk = HotkeyManager.shared
        hk.unregisterAll()
        guard globalHotkeys else { return }
        hk.register(keyCode: kVK_ANSI_B, modifiers: controlKey, id: 1) { [weak self] in
            self?.hotkeyCapture { self?.capture(.active, shadow: true, window: $0) }
        }
        hk.register(keyCode: kVK_ANSI_B, modifiers: controlKey | shiftKey, id: 2) { [weak self] in
            self?.hotkeyCapture { self?.capture(.inactive, shadow: true, window: $0) }
        }
        hk.register(keyCode: kVK_ANSI_C, modifiers: controlKey | optionKey, id: 3) { [weak self] in
            self?.hotkeyCapture { self?.captureBoth(shadow: true, window: $0) }
        }
        hk.register(keyCode: kVK_ANSI_C, modifiers: controlKey | optionKey | cmdKey, id: 4) { [weak self] in
            self?.hotkeyCapture { self?.captureBoth(shadow: false, window: $0) }
        }
    }

    /// Hotkeys use the selected window if it still exists, otherwise the
    /// front window of the app you're in.
    private func hotkeyCapture(_ run: (WindowInfo) -> Void) {
        if let sel = selectedWindowID, let w = ScreenshotEngine.windowInfo(id: sel) {
            run(w)
        } else if let front = ScreenshotEngine.frontmostWindow() {
            run(front)
        } else {
            NSSound.beep()
        }
    }

    // MARK: Capture

    private func ensurePermission() -> Bool {
        if ScreenshotEngine.hasScreenRecordingPermission { return true }
        ScreenshotEngine.requestScreenRecordingPermission()
        screenRecordingGranted = false
        lastOK = false
        status = "✗ Allow Screen Recording for MacToast first (see banner above)."
        return false
    }

    private func fileURL(for win: WindowInfo, mode: CaptureMode, shadow: Bool, stamp: String) -> URL {
        try? FileManager.default.createDirectory(at: saveFolder, withIntermediateDirectories: true)
        let safeOwner = win.ownerName
            .components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>"))
            .joined(separator: "-")
        let name = "\(safeOwner)_\(mode.tag)\(shadow ? "" : "_noshadow")_\(stamp).png"
        return saveFolder.appendingPathComponent(name)
    }

    private func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: Date())
    }

    func capture(_ mode: CaptureMode, shadow: Bool, window: WindowInfo? = nil) {
        guard !busy else { return }
        guard let win = window ?? selectedWindow else {
            status = "Select a window first."; lastOK = false; return
        }
        guard ensurePermission() else { return }

        busy = true; lastOK = false; lastURL = nil
        let url = fileURL(for: win, mode: mode, shadow: shadow, stamp: stamp())
        status = "Capturing \(mode.tag)\(shadow ? "" : " (no shadow)") – don't touch anything…"

        ScreenshotEngine.prepareFocus(for: win, mode: mode) {
            ScreenshotEngine.captureStable(windowID: win.id, shadow: shadow, to: url) { [weak self] result in
                self?.finish(result, okText: url.lastPathComponent)
            }
        }
    }

    func captureBoth(shadow: Bool, window: WindowInfo? = nil) {
        guard !busy else { return }
        guard let win = window ?? selectedWindow else {
            status = "Select a window first."; lastOK = false; return
        }
        guard ensurePermission() else { return }

        busy = true; lastOK = false; lastURL = nil
        let s = stamp()
        let activeURL   = fileURL(for: win, mode: .active, shadow: shadow, stamp: s)
        let inactiveURL = fileURL(for: win, mode: .inactive, shadow: shadow, stamp: s)
        status = "Capturing active – don't touch anything…"

        ScreenshotEngine.prepareFocus(for: win, mode: .active) {
            ScreenshotEngine.captureStable(windowID: win.id, shadow: shadow, to: activeURL) { [weak self] r1 in
                guard let self = self else { return }
                if case .failure = r1 { self.finish(r1, okText: ""); return }
                self.status = "Capturing inactive – don't touch anything…"

                ScreenshotEngine.prepareFocus(for: win, mode: .inactive) {
                    ScreenshotEngine.captureStable(windowID: win.id, shadow: shadow, to: inactiveURL) { r2 in
                        if case .failure = r2 { self.finish(r2, okText: ""); return }
                        self.status = "Lining both shots up…"
                        DispatchQueue.global(qos: .userInitiated).async {
                            ScreenshotEngine.alignPair(activeURL, inactiveURL)
                            DispatchQueue.main.async {
                                self.finish(.success(activeURL), okText: "Both saved – same size, window in the same spot")
                            }
                        }
                    }
                }
            }
        }
    }

    private func finish(_ result: Result<URL, Error>, okText: String) {
        busy = false
        switch result {
        case .success(let url):
            lastOK = true
            lastURL = url
            lastPreview = NSImage(contentsOf: url)
            status = "✓ \(okText)"
            if playSound { NSSound(named: "Tink")?.play() }
        case .failure(let error):
            lastOK = false
            status = "✗ \(error.localizedDescription)"
            if (error as? CaptureError) == .noPermission { screenRecordingGranted = false }
            NSSound.beep()
        }
    }

    // MARK: Misc

    /// Big Sur – Sonoma only pick up a new Screen Recording permission after a relaunch.
    func relaunch() {
        let path = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$0\"", path]
        try? task.run()
        NSApp.terminate(nil)
    }
}
