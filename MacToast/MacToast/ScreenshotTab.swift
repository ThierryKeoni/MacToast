import SwiftUI
import Combine
import AppKit

// ─────────────────────────────────────────────────────────────────────────────
// ScreenshotTab.swift — active / inactive transparent window shots
// (CPPShot / AeroShot style).
// ─────────────────────────────────────────────────────────────────────────────

struct ScreenshotTab: View {
    @EnvironmentObject var model: AppModel
    private let refreshTimer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    permissionBanners
                    targetCard
                    withShadowCard
                    withoutShadowCard
                    optionsCard
                    saveCard
                }
                .padding(14)
            }
            Divider()
            statusBar
        }
        .onAppear { model.refreshWindows() }
        .onReceive(refreshTimer) { _ in
            if !model.busy { model.refreshWindows() }
        }
    }

    // MARK: Sections

    @ViewBuilder private var permissionBanners: some View {
        if !model.screenRecordingGranted {
            PermissionBanner(
                symbol: "camera.badge.ellipsis",
                title: "Screen Recording permission required",
                text: "Without it macOS only gives MacToast an empty picture. System Settings → Privacy & Security → Screen Recording → turn on MacToast. On Big Sur – Sonoma, relaunch MacToast afterwards."
            ) {
                Button("Allow…") {
                    ScreenshotEngine.requestScreenRecordingPermission()
                    ScreenshotEngine.openScreenRecordingSettings()
                }
                .buttonStyle(FilledButton(color: .orange, wide: false))
                Button("Relaunch MacToast") { model.relaunch() }
                    .buttonStyle(BorderlessButtonStyle())
                    .font(.system(size: 11))
            }
        }
    }

    private var targetCard: some View {
        CardBox {
            SectionLabel(text: "Target Window")
            HStack(spacing: 8) {
                Picker("", selection: $model.selectedWindowID) {
                    Text("— Select a window —").tag(Optional<Int>.none)
                    ForEach(model.windows) { w in
                        Text(w.displayName).tag(Optional(w.id))
                    }
                    if let id = model.selectedWindowID, !model.windows.contains(where: { $0.id == id }) {
                        Text("(window closed)").tag(Optional(id))
                    }
                }
                .labelsHidden()
                .pickerStyle(MenuPickerStyle())
                .frame(maxWidth: .infinity)

                Button { model.refreshWindows() } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(BorderlessButtonStyle())
                .help("Refresh window list")
            }
            Text("Tip: errors started from the Terminal Runner tab are selected here automatically.")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
    }

    private var withShadowCard: some View {
        CardBox {
            SectionLabel(text: "Capture With Shadow")
            captureButton("Active Screenshot", "Focuses window → coloured title bar + shadow",
                          symbol: "camera.fill", key: "⌃B", color: blue) {
                model.capture(.active, shadow: true)
            }
            captureButton("Inactive Screenshot", "Stays in background → grey title bar + shadow",
                          symbol: "camera", key: "⌃⇧B", color: grey) {
                model.capture(.inactive, shadow: true)
            }
            captureButton("Capture Both", "Active + inactive, same size, window in the same spot",
                          symbol: "camera.on.rectangle", key: "⌃⌥C", color: purple) {
                model.captureBoth(shadow: true)
            }
        }
    }

    private var withoutShadowCard: some View {
        CardBox {
            SectionLabel(text: "Capture Without Shadow")
            captureButton("Active Screenshot (No Shadow)", "Focuses window → coloured title bar, no shadow",
                          symbol: "camera.fill", key: nil, color: blue.opacity(0.6)) {
                model.capture(.active, shadow: false)
            }
            captureButton("Inactive Screenshot (No Shadow)", "Stays in background → grey title bar, no shadow",
                          symbol: "camera", key: nil, color: grey.opacity(0.6)) {
                model.capture(.inactive, shadow: false)
            }
            captureButton("Capture Both (No Shadow)", "Active + inactive, no shadow, identical size",
                          symbol: "camera.on.rectangle", key: "⌃⌥⌘C", color: purple.opacity(0.6)) {
                model.captureBoth(shadow: false)
            }
        }
    }

    private var optionsCard: some View {
        CardBox {
            SectionLabel(text: "Options")
            Toggle(isOn: $model.globalHotkeys) {
                Text("Hotkeys work everywhere (also when another app is in front)")
                    .font(.system(size: 11.5))
            }
            .toggleStyle(CheckboxToggleStyle())
            Toggle(isOn: $model.playSound) {
                Text("Play a sound when a screenshot is saved")
                    .font(.system(size: 11.5))
            }
            .toggleStyle(CheckboxToggleStyle())

            HStack(spacing: 8) {
                Image(systemName: model.accessibilityGranted ? "checkmark.circle.fill" : "hand.raised")
                    .foregroundColor(model.accessibilityGranted ? .green : .secondary)
                Text(model.accessibilityGranted
                     ? "Precise focus is on (Accessibility allowed)."
                     : "Optional: allow Accessibility so active shots focus the exact window in apps with several windows.")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !model.accessibilityGranted {
                    Button("Allow…") { ScreenshotEngine.requestAccessibility() }
                        .buttonStyle(BorderlessButtonStyle())
                        .font(.system(size: 11))
                }
            }
        }
    }

    private var saveCard: some View {
        CardBox {
            SectionLabel(text: "Save Location")
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                    .foregroundColor(Color(NSColor.controlAccentColor))
                    .font(.system(size: 14))
                Text(model.saveFolder.path)
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Change…") { pickFolder() }
                    .font(.system(size: 11))
                    .buttonStyle(BorderlessButtonStyle())
            }
            .padding(9)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color(NSColor.windowBackgroundColor))
            )
            Button {
                try? FileManager.default.createDirectory(at: model.saveFolder, withIntermediateDirectories: true)
                NSWorkspace.shared.open(model.saveFolder)
            } label: {
                Label("Open Screenshots Folder", systemImage: "arrow.up.right.square")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(FilledButton(color: Color(red: 0.18, green: 0.65, blue: 0.34)))
        }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            if let img = model.lastPreview, !model.busy {
                ZStack {
                    Checkerboard()
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fit)
                }
                .frame(width: 34, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .onTapGesture { if let u = model.lastURL { NSWorkspace.shared.open(u) } }
                .help("Open the last screenshot")
            } else if model.busy {
                ProgressView().scaleEffect(0.55).frame(width: 14, height: 14)
            } else {
                Image(systemName: model.lastOK ? "checkmark.circle.fill" : "info.circle.fill")
                    .foregroundColor(model.lastOK ? .green : .secondary)
                    .font(.system(size: 11))
            }
            Text(model.status)
                .font(.system(size: 10.5))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            if let u = model.lastURL, !model.busy {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([u]) }
                    .font(.system(size: 10))
                    .buttonStyle(BorderlessButtonStyle())
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
    }

    // MARK: Helpers

    private let blue   = Color(red: 0.18, green: 0.48, blue: 0.96)
    private let grey   = Color(red: 0.36, green: 0.36, blue: 0.40)
    private let purple = Color(red: 0.55, green: 0.20, blue: 0.90)

    private func captureButton(_ title: String, _ subtitle: String, symbol: String,
                               key: String?, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 16)).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(subtitle).font(.system(size: 10.5)).opacity(0.82)
                }
                Spacer()
                if let k = key {
                    Text(k).font(.system(size: 11, design: .monospaced)).opacity(0.6)
                }
            }
        }
        .buttonStyle(FilledButton(color: color))
        .disabled(model.selectedWindowID == nil || model.busy)
    }

    private func pickFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.canCreateDirectories = true
        p.allowsMultipleSelection = false
        p.prompt = "Choose"
        guard p.runModal() == .OK, let u = p.url else { return }
        model.saveFolder = u
    }
}
