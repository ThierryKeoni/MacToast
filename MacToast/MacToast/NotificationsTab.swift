import Combine
import SwiftUI
import AppKit
import UserNotifications

// ─────────────────────────────────────────────────────────────────────────────
// NotificationsTab.swift — make your own macOS notifications (like notif;).
//
// Two ways to send:
//  • MacToast (native): real UserNotifications, with the chosen app icon (or
//    your own picture) attached as the image on the right. Works Big Sur → Tahoe.
//  • AppleScript: the 1.0.0 way (`display notification`), shown as Script Editor.
// macOS always shows the sending app's own name in the banner; the App Name
// field is used for the preview.
// ─────────────────────────────────────────────────────────────────────────────

enum NotifIcon: String, CaseIterable, Identifiable {
    case whatsapp = "WhatsApp"
    case messages = "Messages"
    case settings = "Settings"
    case mail     = "Mail"
    case facetime = "FaceTime"
    case twitter  = "Twitter"
    case custom   = "Bell"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .whatsapp: return sfSymbol("message.badge.filled.fill", fallback: "phone.bubble.left.fill")
        case .messages: return "message.fill"
        case .settings: return "gearshape.fill"
        case .mail:     return "envelope.fill"
        case .facetime: return "video.fill"
        case .twitter:  return sfSymbol("bird.fill", fallback: "at")
        case .custom:   return "bell.fill"
        }
    }

    var rgb: (Double, Double, Double) {
        switch self {
        case .whatsapp: return (0.13, 0.74, 0.40)
        case .messages: return (0.20, 0.78, 0.35)
        case .settings: return (0.55, 0.55, 0.57)
        case .mail:     return (0.20, 0.45, 0.90)
        case .facetime: return (0.29, 0.80, 0.35)
        case .twitter:  return (0.11, 0.63, 0.95)
        case .custom:   return (0.90, 0.45, 0.10)
        }
    }

    var color: Color { Color(red: rgb.0, green: rgb.1, blue: rgb.2) }
    var nsColor: NSColor { NSColor(srgbRed: CGFloat(rgb.0), green: CGFloat(rgb.1), blue: CGFloat(rgb.2), alpha: 1) }

    /// Renders the icon (rounded square + white symbol) as a 256 px image.
    func rendered() -> NSImage {
        let size: CGFloat = 256
        let symbolImage = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 120, weight: .medium))
        return NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            self.nsColor.setFill()
            NSBezierPath(roundedRect: rect, xRadius: size * 0.225, yRadius: size * 0.225).fill()
            if let sym = symbolImage {
                let white = NSImage(size: sym.size, flipped: false) { r in
                    sym.draw(in: r)
                    NSColor.white.setFill()
                    r.fill(using: .sourceAtop)
                    return true
                }
                let s = sym.size
                white.draw(in: NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2,
                                      width: s.width, height: s.height))
            }
            return true
        }
    }
}

enum NotifDelivery: String, CaseIterable, Identifiable {
    case native = "MacToast (native)"
    case appleScript = "AppleScript"
    var id: String { rawValue }
}

// MARK: - Manager

final class NotificationManager: ObservableObject {
    @Published var granted = false
    @Published var denied = false

    func checkPermission() {
        UNUserNotificationCenter.current().getNotificationSettings { s in
            DispatchQueue.main.async {
                self.granted = s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
                self.denied = s.authorizationStatus == .denied
            }
        }
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            self.checkPermission()
        }
    }

    func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            NSWorkspace.shared.open(url)
        }
    }

    func sendNative(title: String, subtitle: String, body: String, sound: Bool, image: NSImage?,
                    done: @escaping (String?) -> Void) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.subtitle = subtitle
        content.body = body
        if sound { content.sound = .default }
        if let img = image, let url = Self.writeTempPNG(img),
           let att = try? UNNotificationAttachment(identifier: "icon", url: url, options: nil) {
            content.attachments = [att]
        }
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req) { error in
            DispatchQueue.main.async { done(error?.localizedDescription) }
        }
    }

    func sendAppleScript(title: String, subtitle: String, body: String, sound: Bool) {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        }
        var script = "display notification \"\(esc(body))\" with title \"\(esc(title))\""
        if !subtitle.isEmpty { script += " subtitle \"\(esc(subtitle))\"" }
        if sound { script += " sound name \"default\"" }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-e", script]
        try? task.run()
    }

    /// UNNotificationAttachment moves the file it's given, so write a fresh one every time.
    private static func writeTempPNG(_ image: NSImage) -> URL? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MacToastIcon-\(UUID().uuidString).png")
        do { try png.write(to: url); return url } catch { return nil }
    }
}

// MARK: - Preview card

struct NotifPreviewCard: View {
    let appName: String
    let title: String
    let subtitle: String
    let bodyText: String
    let icon: NotifIcon
    let customImage: NSImage?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Group {
                if let img = customImage {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(icon.color)
                        Image(systemName: icon.symbol).font(.system(size: 18)).foregroundColor(.white)
                    }
                }
            }
            .frame(width: 40, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .shadow(color: Color.black.opacity(0.15), radius: 3, y: 1)

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(appName.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(.secondary)
                        .tracking(0.4)
                    Spacer()
                    Text("now").font(.system(size: 9)).foregroundColor(.secondary)
                }
                Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary).lineLimit(1)
                }
                Text(bodyText)
                    .font(.system(size: 11))
                    .foregroundColor(Color(NSColor.secondaryLabelColor))
                    .lineLimit(2)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(NSColor.windowBackgroundColor))
                .shadow(color: Color.black.opacity(0.13), radius: 8, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(NSColor.separatorColor).opacity(0.4), lineWidth: 1)
        )
    }
}

// MARK: - Tab

struct NotificationsTab: View {
    @StateObject private var mgr = NotificationManager()

    @State private var appName  = "WhatsApp"
    @State private var title    = "John Appleseed"
    @State private var subtitle = ""
    @State private var bodyText = "Hey, are you free tonight? 🎉"
    @State private var icon: NotifIcon = .whatsapp
    @State private var customImage: NSImage? = nil
    @State private var attachIcon = true
    @State private var delivery: NotifDelivery = .native
    @State private var sound    = true
    @State private var repeatN: Double = 1
    @State private var delay: Double = 0
    @State private var statusTxt = ""
    @State private var sending   = false

    private let presets: [(String, NotifIcon, String, String)] = [
        ("WhatsApp", .whatsapp, "John Appleseed",      "Hey, are you free tonight? 🎉"),
        ("Messages", .messages, "Mom",                 "Don't forget dinner at 7!"),
        ("Settings", .settings, "Software Update",     "A macOS update is available."),
        ("Mail",     .mail,     "Apple",               "Your receipt from the App Store."),
        ("FaceTime", .facetime, "Incoming Video Call", "Sarah is calling…"),
        ("Twitter",  .twitter,  "Twitter",             "You have 12 new notifications."),
    ]

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                if delivery == .native && !mgr.granted {
                    PermissionBanner(
                        symbol: "bell.slash.fill",
                        title: "Notification permission required",
                        text: mgr.denied
                            ? "Notifications for MacToast are turned off. Turn them on in System Settings → Notifications → MacToast."
                            : "Click Grant and allow MacToast to send notifications."
                    ) {
                        if mgr.denied {
                            Button("Open Settings") { mgr.openSettings() }
                                .buttonStyle(FilledButton(color: .orange, wide: false))
                        } else {
                            Button("Grant") { mgr.requestPermission() }
                                .buttonStyle(FilledButton(color: .orange, wide: false))
                        }
                    }
                }

                CardBox {
                    SectionLabel(text: "Quick App Presets")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(presets, id: \.0) { p in
                            Button { applyPreset(p) } label: { presetLabel(p) }
                                .buttonStyle(BorderlessButtonStyle())
                        }
                    }
                }

                CardBox {
                    SectionLabel(text: "App Icon Style")
                    HStack(spacing: 8) {
                        ForEach(NotifIcon.allCases) { i in
                            Button { icon = i; customImage = nil } label: { iconChoice(i) }
                                .buttonStyle(BorderlessButtonStyle())
                        }
                        Button(action: pickCustomImage) {
                            VStack(spacing: 4) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(Color.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [4]))
                                        .frame(width: 34, height: 34)
                                    if let img = customImage {
                                        Image(nsImage: img).resizable().frame(width: 34, height: 34)
                                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    } else {
                                        Image(systemName: "photo").font(.system(size: 14)).foregroundColor(.secondary)
                                    }
                                }
                                Text("Image…").font(.system(size: 8.5, weight: customImage != nil ? .semibold : .regular))
                                    .foregroundColor(.secondary)
                            }
                            .opacity(customImage != nil ? 1 : 0.6)
                        }
                        .buttonStyle(BorderlessButtonStyle())
                        .help("Use your own picture (e.g. a real app icon)")
                    }
                    .frame(maxWidth: .infinity)
                }

                CardBox {
                    SectionLabel(text: "Notification Content")
                    field("App Name", placeholder: "e.g. WhatsApp (preview)", text: $appName)
                    field("Title", placeholder: "Sender or subject", text: $title)
                    field("Subtitle", placeholder: "Optional", text: $subtitle)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Body").font(.system(size: 10.5, weight: .medium)).foregroundColor(.secondary)
                        TextEditor(text: $bodyText)
                            .font(.system(size: 11.5))
                            .frame(minHeight: 70, maxHeight: 110)
                            .padding(5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color(NSColor.textBackgroundColor))
                                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color(NSColor.separatorColor), lineWidth: 1))
                            )
                    }
                }

                CardBox {
                    SectionLabel(text: "Options")
                    Picker("Send via", selection: $delivery) {
                        ForEach(NotifDelivery.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .font(.system(size: 11.5))

                    if delivery == .native {
                        Toggle(isOn: $attachIcon) {
                            Text("Show the icon as picture in the notification").font(.system(size: 11.5))
                        }
                        .toggleStyle(CheckboxToggleStyle())
                    } else {
                        Text("AppleScript notifications appear as Script Editor and can't show a picture.")
                            .font(.system(size: 10)).foregroundColor(.secondary)
                    }
                    Toggle(isOn: $sound) {
                        Text("Play notification sound").font(.system(size: 11.5))
                    }
                    .toggleStyle(CheckboxToggleStyle())

                    HStack(spacing: 10) {
                        Text("Repeat \(Int(repeatN))×").font(.system(size: 11.5)).frame(width: 92, alignment: .leading)
                        Slider(value: $repeatN, in: 1...10, step: 1)
                    }
                    HStack(spacing: 10) {
                        Text(delay == 0 ? "Send now" : "Wait \(Int(delay)) s").font(.system(size: 11.5))
                            .frame(width: 92, alignment: .leading)
                        Slider(value: $delay, in: 0...30, step: 1)
                    }
                    Text("A wait gives you time to set up the screen before the banner shows up.")
                        .font(.system(size: 10)).foregroundColor(.secondary)
                }

                CardBox {
                    SectionLabel(text: "Live Preview")
                    NotifPreviewCard(appName: appName.isEmpty ? "App" : appName,
                                     title: title.isEmpty ? "Title" : title,
                                     subtitle: subtitle,
                                     bodyText: bodyText.isEmpty ? "Message" : bodyText,
                                     icon: icon, customImage: customImage)
                }

                Button { sendAll() } label: {
                    HStack(spacing: 8) {
                        if sending {
                            ProgressView().scaleEffect(0.6).frame(width: 14, height: 14)
                        } else {
                            Image(systemName: "bell.badge.fill")
                        }
                        Text("Send Notification\(Int(repeatN) > 1 ? " ×\(Int(repeatN))" : "")")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                }
                .buttonStyle(FilledButton(color: icon.color))
                .disabled(sending || (delivery == .native && !mgr.granted))

                if !statusTxt.isEmpty {
                    Text(statusTxt).font(.system(size: 10.5)).foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding(14)
        }
        .onAppear { mgr.checkPermission() }
    }

    // MARK: Pieces

    private func presetLabel(_ p: (String, NotifIcon, String, String)) -> some View {
        HStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(p.1.color).frame(width: 18, height: 18)
                Image(systemName: p.1.symbol).font(.system(size: 9)).foregroundColor(.white)
            }
            Text(p.0).font(.system(size: 11, weight: .medium)).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(icon == p.1 && customImage == nil ? p.1.color.opacity(0.18) : Color(NSColor.controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(icon == p.1 && customImage == nil ? p.1.color.opacity(0.55)
                                  : Color(NSColor.separatorColor).opacity(0.4), lineWidth: 1))
        )
        .foregroundColor(.primary)
    }

    private func iconChoice(_ i: NotifIcon) -> some View {
        let on = icon == i && customImage == nil
        return VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(i.color).frame(width: 34, height: 34)
                    .shadow(color: on ? i.color.opacity(0.45) : .clear, radius: 5, y: 2)
                Image(systemName: i.symbol).font(.system(size: 14)).foregroundColor(.white)
            }
            Text(i.rawValue)
                .font(.system(size: 8.5, weight: on ? .semibold : .regular))
                .foregroundColor(on ? i.color : .secondary)
                .lineLimit(1)
        }
        .opacity(on ? 1 : 0.5)
        .scaleEffect(on ? 1.08 : 1)
    }

    private func field(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(.secondary)
                .frame(width: 62, alignment: .trailing)
            TextField(placeholder, text: text)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .font(.system(size: 11.5))
        }
    }

    // MARK: Actions

    private func applyPreset(_ p: (String, NotifIcon, String, String)) {
        appName = p.0; icon = p.1; title = p.2; subtitle = ""; bodyText = p.3; customImage = nil
    }

    private func pickCustomImage() {
        let p = NSOpenPanel()
        p.allowedFileTypes = ["png", "jpg", "jpeg", "heic", "tiff", "icns", "gif"]
        p.allowsMultipleSelection = false
        guard p.runModal() == .OK, let u = p.url, let img = NSImage(contentsOf: u) else { return }
        customImage = img
    }

    private func sendAll() {
        let count = Int(repeatN)
        let start = delay
        sending = true
        statusTxt = start > 0 ? "Sending in \(Int(start)) s…" : ""
        var sent = 0
        let picture: NSImage? = (delivery == .native && attachIcon) ? (customImage ?? icon.rendered()) : nil
        let t = title, st = subtitle, b = bodyText, snd = sound, mode = delivery

        for i in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + start + Double(i) * 0.65) {
                let after: (String?) -> Void = { err in
                    sent += 1
                    statusTxt = err.map { "✗ \($0)" } ?? "Sent \(sent) / \(count) ✓"
                    if sent == count { sending = false }
                }
                if mode == .native {
                    mgr.sendNative(title: t, subtitle: st, body: b, sound: snd, image: picture, done: after)
                } else {
                    mgr.sendAppleScript(title: t, subtitle: st, body: b, sound: snd)
                    after(nil)
                }
            }
        }
    }
}
