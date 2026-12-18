import Combine
import Foundation
import AppKit

// ─────────────────────────────────────────────────────────────────────────────
// ScriptRunner.swift — runs the error scripts (.sh / .command with zsh,
// .scpt / .applescript with osascript), keeps their output and can stop them.
// ─────────────────────────────────────────────────────────────────────────────

final class ScriptRunner: ObservableObject {
    static let shared = ScriptRunner()

    @Published private(set) var running: [Int32: String] = [:]
    @Published private(set) var log: [String] = []

    static let supportedExtensions: Set<String> = ["sh", "command", "zsh", "scpt", "applescript"]

    private var processes: [Int32: Process] = [:]

    func run(_ url: URL) {
        let task = Process()
        switch url.pathExtension.lowercased() {
        case "scpt", "applescript":
            task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        default:
            // zsh is the default shell since Catalina; bash scripts with a
            // #!/bin/bash line still run fine through zsh in almost all cases.
            task.executableURL = URL(fileURLWithPath: "/bin/zsh")
        }
        task.arguments = [url.path]
        task.currentDirectoryURL = url.deletingLastPathComponent()

        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            DispatchQueue.main.async { self?.append(text) }
        }

        let name = url.lastPathComponent
        task.terminationHandler = { [weak self] p in
            pipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async {
                self?.running[p.processIdentifier] = nil
                self?.processes[p.processIdentifier] = nil
                self?.append("■ \(name) finished (exit \(p.terminationStatus))")
            }
        }

        do {
            try task.run()
            running[task.processIdentifier] = name
            processes[task.processIdentifier] = task
            append("▶ \(name)")
        } catch {
            append("✗ Could not run \(name): \(error.localizedDescription)")
        }
    }

    /// Stops every running script, including the osascript dialogs they started.
    func stopAll() {
        for (pid, p) in processes {
            let kill = Process()
            kill.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
            kill.arguments = ["-TERM", "-P", "\(pid)"]
            try? kill.run()
            kill.waitUntilExit()
            p.terminate()
        }
        if !processes.isEmpty { append("■ Stopped all scripts") }
    }

    func clearLog() { log.removeAll() }

    private func append(_ text: String) {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        log.append(contentsOf: lines)
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }
}

// MARK: - Presets

/// Example "crazy error" scripts. Written to the Scripts folder on request.
enum ScriptPresets {
    static let all: [(name: String, body: String)] = [
        ("01 App Quit Unexpectedly.sh", """
        #!/bin/zsh
        # Classic "quit unexpectedly" alert.
        osascript -e 'display alert "“Finder” quit unexpectedly." message "Click Reopen to open the application again. Click Report to see more details or send a report to Apple." as critical buttons {"Ignore", "Report…", "Reopen"} default button "Reopen"'
        """),

        ("02 Stop Error.sh", """
        #!/bin/zsh
        # Dialog with the red stop icon.
        osascript -e 'display dialog "The operation can’t be completed because an unexpected error occurred (error code -36)." with title "Finder" buttons {"OK"} default button "OK" with icon stop'
        """),

        ("03 Caution Warning.sh", """
        #!/bin/zsh
        # Dialog with the yellow caution icon.
        osascript -e 'display dialog "Your startup disk is almost full. You need to make more space available on your startup disk by deleting files." with title "Startup Disk Full" buttons {"Manage…", "OK"} default button "OK" with icon caution'
        """),

        ("04 Note Message.sh", """
        #!/bin/zsh
        # Dialog with the note (info) icon.
        osascript -e 'display dialog "Software Update is required to connect to your device." with title "Software Update" buttons {"Not Now", "Install"} default button "Install" with icon note'
        """),

        ("05 Error Storm.sh", """
        #!/bin/zsh
        # Opens 8 error dialogs one after another – the classic crazy error chain.
        for i in {1..8}; do
          osascript -e "display dialog \\"An unknown error occurred. (-$((i * 1000 + 43)))\\" with title \\"Error $i\\" buttons {\\"OK\\"} default button \\"OK\\" with icon stop" &
          sleep 0.35
        done
        wait
        """),

        ("06 Auto-closing Warning.sh", """
        #!/bin/zsh
        # Closes by itself after 5 seconds.
        osascript -e 'display dialog "Your Mac will restart in 5 seconds because of a problem." with title "Kernel Panic" buttons {"Restart"} default button "Restart" with icon stop giving up after 5'
        """),
    ]

    static let templates: [(title: String, line: String)] = [
        ("Stop dialog", #"osascript -e 'display dialog "Message" with title "Title" buttons {"OK"} default button "OK" with icon stop'"#),
        ("Caution dialog", #"osascript -e 'display dialog "Message" with title "Title" buttons {"OK"} default button "OK" with icon caution'"#),
        ("Note dialog", #"osascript -e 'display dialog "Message" with title "Title" buttons {"OK"} default button "OK" with icon note'"#),
        ("Critical alert", #"osascript -e 'display alert "Title" message "Message" as critical buttons {"OK"} default button "OK"'"#),
        ("Run in background (&)", #"osascript -e 'display dialog "Message" with icon stop buttons {"OK"}' &"#),
        ("Wait 1 second", "sleep 1"),
        ("Notification", #"osascript -e 'display notification "Message" with title "Title"'"#),
    ]

    /// Writes the presets that don't exist yet. Returns how many were written.
    @discardableResult
    static func install(into folder: URL) -> Int {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var count = 0
        for p in all {
            let url = folder.appendingPathComponent(p.name)
            guard !fm.fileExists(atPath: url.path) else { continue }
            if (try? (p.body + "\n").write(to: url, atomically: true, encoding: .utf8)) != nil {
                try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
                count += 1
            }
        }
        return count
    }
}
