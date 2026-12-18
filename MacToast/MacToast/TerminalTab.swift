import Combine
import SwiftUI
import AppKit

// ─────────────────────────────────────────────────────────────────────────────
// TerminalTab.swift — "Terminal Runner": run error scripts from a folder
// (default ~/Desktop/Scripts) so they look like a real macOS Crazy Error.
// ─────────────────────────────────────────────────────────────────────────────

struct TerminalErrorsTab: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var runner = ScriptRunner.shared

    @State private var commandFiles: [URL] = []
    @State private var selectedCommand: URL?
    @State private var showingCreator = false
    @AppStorage("autoSelectNewWindow") private var autoSelect = true
    @AppStorage("bringErrorToFront") private var bringToFront = false

    private var folderExists: Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: model.scriptsFolder.path, isDirectory: &isDir) && isDir.boolValue
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Button { showingCreator = true } label: {
                    Label("Create Error CMD", systemImage: "plus.square.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(FilledButton(color: .blue))

                libraryCard
                commandsCard
                optionsCard

                HStack(spacing: 8) {
                    Button { runSelected() } label: {
                        Label("Run Terminal Command", systemImage: "terminal").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(FilledButton(color: Color(white: 0.12)))
                    .disabled(selectedCommand == nil)

                    Button { runner.stopAll() } label: {
                        Label("Stop All", systemImage: "stop.fill")
                    }
                    .buttonStyle(FilledButton(color: .red, wide: false))
                    .disabled(runner.running.isEmpty)
                }

                logCard
            }
            .padding(14)
        }
        .onAppear { loadCommands() }
        .sheet(isPresented: $showingCreator, onDismiss: loadCommands) {
            ScriptCreatorView(folderURL: model.scriptsFolder) { url in
                loadCommands()
                selectedCommand = url
                launch(url)
            }
        }
    }

    // MARK: Cards

    private var libraryCard: some View {
        CardBox {
            SectionLabel(text: "Terminal Library")
            HStack(spacing: 10) {
                Image(systemName: folderExists ? "terminal.fill" : "folder.badge.questionmark")
                    .foregroundColor(.secondary)
                Text(folderExists ? model.scriptsFolder.path : "\(model.scriptsFolder.path) (not found)")
                    .font(.system(size: 11, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button { loadCommands() } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .bold))
                }
                .buttonStyle(BorderlessButtonStyle())
                .help("Reload")
                Button("Open") {
                    try? FileManager.default.createDirectory(at: model.scriptsFolder, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(model.scriptsFolder)
                }
                .buttonStyle(BorderlessButtonStyle())
                Button("Change") { selectFolder() }.buttonStyle(BorderlessButtonStyle())
            }
            .padding(8)
            .background(Color.black.opacity(0.05).cornerRadius(6))
        }
    }

    private var commandsCard: some View {
        CardBox {
            HStack {
                SectionLabel(text: "Available Commands (.sh .command .scpt .applescript)")
                Spacer()
            }
            VStack {
                if commandFiles.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Text("No scripts found.").font(.system(size: 11)).foregroundColor(.secondary)
                        Button("Add example error presets") {
                            ScriptPresets.install(into: model.scriptsFolder)
                            loadCommands()
                        }
                        .buttonStyle(FilledButton(color: .blue, wide: false))
                    }
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(commandFiles, id: \.self) { file in
                                commandRow(file)
                            }
                        }
                    }
                }
            }
            .frame(height: 190)
        }
    }

    private func commandRow(_ file: URL) -> some View {
        let on = selectedCommand == file
        return HStack {
            Image(systemName: file.pathExtension.lowercased().hasPrefix("scpt") || file.pathExtension.lowercased() == "applescript"
                  ? "applescript" : sfSymbol("apple.terminal", fallback: "chevron.right.square"))
                .foregroundColor(on ? .white : .green)
            Text(file.lastPathComponent).font(.system(size: 11))
                .foregroundColor(on ? .white : .primary)
            Spacer()
        }
        .padding(6)
        .background(on ? Color(NSColor.controlAccentColor) : Color.clear)
        .cornerRadius(4)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { selectedCommand = file; launch(file) }
        .onTapGesture { selectedCommand = file }
        .contextMenu {
            Button("Run") { launch(file) }
            Button("Edit in TextEdit") {
                NSWorkspace.shared.openFile(file.path, withApplication: "TextEdit")
            }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
        }
    }

    private var optionsCard: some View {
        CardBox {
            SectionLabel(text: "Options")
            Toggle(isOn: $autoSelect) {
                Text("Select the new error window in the Screenshot tab").font(.system(size: 11.5))
            }
            .toggleStyle(CheckboxToggleStyle())
            Toggle(isOn: $bringToFront) {
                Text("Bring the error to the front (active) when it appears").font(.system(size: 11.5))
            }
            .toggleStyle(CheckboxToggleStyle())
            Text("Double-click a script to run it. Right-click for Edit / Show in Finder.")
                .font(.system(size: 10)).foregroundColor(.secondary)
        }
    }

    private var logCard: some View {
        CardBox {
            HStack {
                SectionLabel(text: runner.running.isEmpty ? "Output" : "Output · \(runner.running.count) running")
                Spacer()
                Button("Clear") { runner.clearLog() }
                    .buttonStyle(BorderlessButtonStyle())
                    .font(.system(size: 10.5))
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(runner.log.enumerated()), id: \.offset) { item in
                            Text(item.element)
                                .font(.system(size: 10, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(item.offset)
                        }
                    }
                }
                .frame(height: 70)
                .onChange(of: runner.log.count) { n in
                    if n > 0 { proxy.scrollTo(n - 1, anchor: .bottom) }
                }
            }
        }
    }

    // MARK: Actions

    private func runSelected() {
        guard let cmd = selectedCommand else { return }
        launch(cmd)
    }

    private func launch(_ url: URL) {
        let before = Set(ScreenshotEngine.listWindows().map(\.id))
        runner.run(url)
        if autoSelect || bringToFront {
            model.watchForNewWindow(existing: before, bringToFront: bringToFront)
        }
    }

    private func selectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let u = panel.url {
            model.scriptsFolder = u
            loadCommands()
        }
    }

    private func loadCommands() {
        let files = (try? FileManager.default.contentsOfDirectory(at: model.scriptsFolder,
                                                                  includingPropertiesForKeys: nil,
                                                                  options: [.skipsHiddenFiles])) ?? []
        commandFiles = files
            .filter { ScriptRunner.supportedExtensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        if let sel = selectedCommand, !commandFiles.contains(sel) { selectedCommand = nil }
    }
}

// MARK: - Script creator

struct ScriptCreatorView: View {
    @Environment(\.presentationMode) private var presentationMode
    let folderURL: URL
    var onRun: (URL) -> Void

    @State private var scriptName = ""
    @State private var scriptContent = "#!/bin/zsh\n"
    @State private var error = ""

    private var isValid: Bool {
        scriptName.trimmingCharacters(in: .whitespaces).count >= 3 && scriptContent.count > 15
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Create Terminal Command").font(.headline)

            TextField("Filename (e.g. MyError.sh)", text: $scriptName)
                .textFieldStyle(RoundedBorderTextFieldStyle())

            HStack {
                Text("Saved in \(folderURL.path)")
                    .font(.system(size: 10)).foregroundColor(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
                Menu("Insert") {
                    ForEach(ScriptPresets.templates, id: \.title) { t in
                        Button(t.title) {
                            if !scriptContent.hasSuffix("\n") { scriptContent += "\n" }
                            scriptContent += t.line + "\n"
                        }
                    }
                }
                .menuStyle(BorderlessButtonMenuStyle())
                .frame(width: 70)
            }

            TextEditor(text: $scriptContent)
                .font(.system(size: 12, design: .monospaced))
                .frame(height: 180)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.25)))

            if !error.isEmpty {
                Text(error).font(.system(size: 10.5)).foregroundColor(.red)
            }

            HStack {
                Button("Cancel") { presentationMode.wrappedValue.dismiss() }
                    .buttonStyle(BorderlessButtonStyle())
                Spacer()
                Button("Save") { if save() != nil { presentationMode.wrappedValue.dismiss() } }
                    .buttonStyle(FilledButton(color: isValid ? .blue : .gray, wide: false))
                    .disabled(!isValid)
                Button("Save & Run") {
                    if let url = save() {
                        presentationMode.wrappedValue.dismiss()
                        onRun(url)
                    }
                }
                .buttonStyle(FilledButton(color: isValid ? .green : .gray, wide: false))
                .disabled(!isValid)
            }
        }
        .padding()
        .frame(width: 460)
    }

    private func save() -> URL? {
        let fm = FileManager.default
        let clean = scriptName.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/", with: "-")
        let ext = (clean as NSString).pathExtension.lowercased()
        let name = ScriptRunner.supportedExtensions.contains(ext) ? clean : clean + ".sh"
        let url = folderURL.appendingPathComponent(name)
        do {
            try fm.createDirectory(at: folderURL, withIntermediateDirectories: true)
            try scriptContent.write(to: url, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
            return url
        } catch {
            self.error = "Could not save: \(error.localizedDescription)"
            return nil
        }
    }
}
