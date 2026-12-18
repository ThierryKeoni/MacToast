import AppKit
import CoreGraphics
import ImageIO
import ApplicationServices

// ─────────────────────────────────────────────────────────────────────────────
// ScreenshotEngine.swift — window listing, focus handling and capture.
//
// What changed vs 1.0.0:
//  • Permission is checked with CGPreflightScreenCaptureAccess. On Big Sur–
//    Sonoma the window list shows other apps even WITHOUT permission, so the
//    old check always passed and screenshots silently came out empty
//    (the Monterey bug).
//  • No more fixed delays. MacToast keeps capturing the window until two
//    frames in a row are pixel-identical, so focus / title-bar fades and the
//    "zoom" animation of dialogs on Sequoia and older are never caught
//    half-way.
//  • "Capture Both" lines the two images up by the window's real (opaque)
//    pixels instead of a hard-coded offset that only fitted Tahoe.
// ─────────────────────────────────────────────────────────────────────────────

enum CaptureMode {
    case active, inactive
    var tag: String { self == .active ? "active" : "inactive" }
}

struct WindowInfo: Identifiable, Hashable {
    let id: Int
    let name: String
    let ownerName: String
    let pid: pid_t
    let bounds: CGRect
    let layer: Int

    static func == (a: WindowInfo, b: WindowInfo) -> Bool {
        a.id == b.id && a.name == b.name && a.ownerName == b.ownerName
            && a.pid == b.pid && a.bounds == b.bounds && a.layer == b.layer
    }

    func hash(into h: inout Hasher) {
        h.combine(id); h.combine(name); h.combine(ownerName); h.combine(pid)
    }

    var displayName: String {
        let base = ownerName + (name.isEmpty ? "" : " – \(name)")
        return "\(base)  (\(Int(bounds.width))×\(Int(bounds.height)))"
    }
}

enum CaptureError: LocalizedError, Equatable {
    case noPermission, windowGone, encode, write(String)
    var errorDescription: String? {
        switch self {
        case .noPermission: return "Screen Recording permission is missing"
        case .windowGone:   return "The window is gone (closed or hidden)"
        case .encode:       return "Could not encode the image"
        case .write(let m): return "Could not save: \(m)"
        }
    }
}

enum ScreenshotEngine {

    private static let ownPID = ProcessInfo.processInfo.processIdentifier
    private static let ignoredOwners: Set<String> = ["Window Server", "Dock"]

    // MARK: Permission

    static var hasScreenRecordingPermission: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Shows the system prompt the first time; later calls just return the state.
    @discardableResult
    static func requestScreenRecordingPermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    static func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    static var hasAccessibility: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    // MARK: Window list

    static func listWindows() -> [WindowInfo] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap(makeInfo)
    }

    static func windowInfo(id: Int) -> WindowInfo? {
        guard let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(id)) as? [[String: Any]],
              let first = list.first else { return nil }
        return makeInfo(first)
    }

    /// Topmost window of the frontmost app (used by the global hotkeys when
    /// nothing is selected). Falls back to the topmost window on screen.
    static func frontmostWindow() -> WindowInfo? {
        let all = listWindows()
        if let front = NSWorkspace.shared.frontmostApplication?.processIdentifier,
           let w = all.first(where: { $0.pid == front }) {
            return w
        }
        return all.first(where: { $0.layer == 0 }) ?? all.first
    }

    private static func makeInfo(_ info: [String: Any]) -> WindowInfo? {
        guard let wid   = info[kCGWindowNumber as String] as? Int,
              let owner = info[kCGWindowOwnerName as String] as? String,
              let pid   = info[kCGWindowOwnerPID as String] as? pid_t,
              pid != ownPID,
              !ignoredOwners.contains(owner)
        else { return nil }

        if let alpha = info[kCGWindowAlpha as String] as? Double, alpha <= 0.01 { return nil }

        var rect = CGRect.zero
        if let b = info[kCGWindowBounds as String] as? NSDictionary,
           let r = CGRect(dictionaryRepresentation: b as CFDictionary) {
            rect = r
        }
        // Skip menu-bar extras and other tiny system chrome.
        if rect.width < 60 || rect.height < 30 { return nil }

        let layer = info[kCGWindowLayer as String] as? Int ?? 0
        let name  = info[kCGWindowName as String] as? String ?? ""
        return WindowInfo(id: wid, name: name, ownerName: owner, pid: pid, bounds: rect, layer: layer)
    }

    // MARK: Focus

    /// Puts the target into the right state (focused or in the background) and
    /// calls `done` on the main queue once macOS reports that state.
    static func prepareFocus(for window: WindowInfo, mode: CaptureMode, done: @escaping () -> Void) {
        switch mode {
        case .active:
            activateTarget(window)
            waitUntil(timeout: 2.0, { frontmostPID() == window.pid }) {
                raiseWithAccessibility(window)
                done()
            }

        case .inactive:
            activateMacToast()
            waitUntil(timeout: 1.2, { frontmostPID() != window.pid }) {
                if frontmostPID() == window.pid {
                    // macOS 14+ can refuse to let us take focus (e.g. when a
                    // hotkey was used). Hand focus to Finder instead.
                    activateFallbackApp(excluding: window.pid)
                    waitUntil(timeout: 1.0, { frontmostPID() != window.pid }, then: done)
                } else {
                    done()
                }
            }
        }
    }

    static func activateMacToast() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0.isVisible && $0.canBecomeKey })?.makeKeyAndOrderFront(nil)
    }

    private static func activateTarget(_ window: WindowInfo) {
        guard let app = NSRunningApplication(processIdentifier: window.pid) else { return }
        if #available(macOS 14.0, *) {
            NSApp.yieldActivation(to: app)
            app.activate(options: [])
        } else {
            app.activate(options: [.activateIgnoringOtherApps])
        }
    }

    private static func activateFallbackApp(excluding pid: pid_t) {
        let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
        if let f = finder, f.processIdentifier != pid {
            if #available(macOS 14.0, *) { f.activate(options: []) }
            else { f.activate(options: [.activateIgnoringOtherApps]) }
        }
    }

    /// With Accessibility allowed, raise the exact window (apps with several
    /// windows otherwise only get their *last used* window focused).
    private static func raiseWithAccessibility(_ window: WindowInfo) {
        guard AXIsProcessTrusted() else { return }
        let app = AXUIElementCreateApplication(window.pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let axWindows = value as? [AXUIElement] else { return }

        for w in axWindows {
            var posRef: CFTypeRef?
            var sizeRef: CFTypeRef?
            var pos = CGPoint.zero
            var size = CGSize.zero
            if AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &posRef) == .success,
               let p = posRef, CFGetTypeID(p) == AXValueGetTypeID() {
                AXValueGetValue(p as! AXValue, .cgPoint, &pos)
            }
            if AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &sizeRef) == .success,
               let s = sizeRef, CFGetTypeID(s) == AXValueGetTypeID() {
                AXValueGetValue(s as! AXValue, .cgSize, &size)
            }
            let close = abs(pos.x - window.bounds.minX) < 3 && abs(pos.y - window.bounds.minY) < 3
                && abs(size.width - window.bounds.width) < 3
            if close {
                AXUIElementPerformAction(w, kAXRaiseAction as CFString)
                AXUIElementSetAttributeValue(w, kAXMainAttribute as CFString, kCFBooleanTrue)
                return
            }
        }
    }

    static func frontmostPID() -> pid_t? {
        NSWorkspace.shared.frontmostApplication?.processIdentifier
    }

    /// Polls `condition` on the main queue every 50 ms.
    static func waitUntil(timeout: TimeInterval, _ condition: @escaping () -> Bool, then: @escaping () -> Void) {
        let start = Date()
        func check() {
            if condition() || Date().timeIntervalSince(start) > timeout { then(); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: check)
        }
        check()
    }

    // MARK: Capture

    /// Captures the window repeatedly until two frames in a row are identical,
    /// then saves that frame. Runs off the main thread; `done` is called on main.
    static func captureStable(windowID: Int, shadow: Bool, to url: URL,
                              done: @escaping (Result<URL, Error>) -> Void) {
        guard hasScreenRecordingPermission else { done(.failure(CaptureError.noPermission)); return }

        DispatchQueue.global(qos: .userInitiated).async {
            let result = stableCapture(windowID: windowID, shadow: shadow, to: url)
            DispatchQueue.main.async { done(result) }
        }
    }

    private static func stableCapture(windowID: Int, shadow: Bool, to url: URL) -> Result<URL, Error> {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacToast-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // Let the focus change start before the first frame.
        Thread.sleep(forTimeInterval: 0.15)

        var previous: (w: Int, h: Int, data: Data)?
        var lastFile: URL?

        for attempt in 0..<12 {
            let frame = tmpDir.appendingPathComponent("frame\(attempt).png")
            guard runScreencapture(windowID: windowID, shadow: shadow, to: frame),
                  let pixels = pixelData(of: frame) else { break }

            if let p = previous, p.w == pixels.w, p.h == pixels.h, p.data == pixels.data {
                return moveIntoPlace(frame, url)            // stable → done
            }
            previous = pixels
            lastFile = frame
            Thread.sleep(forTimeInterval: 0.12)
        }

        // Never fully settled (e.g. an animated window) → keep the newest frame.
        if let f = lastFile { return moveIntoPlace(f, url) }

        // screencapture refused this window → try the CoreGraphics route.
        return captureWithCoreGraphics(windowID: windowID, shadow: shadow, to: url)
    }

    private static func runScreencapture(windowID: Int, shadow: Bool, to url: URL) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        // -x = no shutter sound, -o = no shadow, -l = window ID
        var args = ["-x", "-t", "png"]
        if !shadow { args.append("-o") }
        args += ["-l", "\(windowID)", url.path]
        task.arguments = args
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return false }
        task.waitUntilExit()
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        return task.terminationStatus == 0 && size > 0
    }

    private static func pixelData(of url: URL) -> (w: Int, h: Int, data: Data)? {
        guard let img = loadImage(url)?.image,
              let data = img.dataProvider?.data as Data? else { return nil }
        return (img.width, img.height, data)
    }

    private static func moveIntoPlace(_ from: URL, _ to: URL) -> Result<URL, Error> {
        do {
            if FileManager.default.fileExists(atPath: to.path) {
                try FileManager.default.removeItem(at: to)
            }
            try FileManager.default.moveItem(at: from, to: to)
            return .success(to)
        } catch {
            return .failure(CaptureError.write(error.localizedDescription))
        }
    }

    private static func captureWithCoreGraphics(windowID: Int, shadow: Bool, to url: URL) -> Result<URL, Error> {
        guard windowInfo(id: windowID) != nil else { return .failure(CaptureError.windowGone) }
        let options: CGWindowImageOption = shadow ? [.bestResolution] : [.boundsIgnoreFraming, .bestResolution]
        guard let image = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(windowID), options),
              image.width > 1 else {
            return .failure(CaptureError.windowGone)
        }
        let dpi = 72.0 * Double(NSScreen.main?.backingScaleFactor ?? 1)
        return writePNG(image, dpi: dpi, to: url) ? .success(url) : .failure(CaptureError.encode)
    }

    // MARK: Image helpers

    static func loadImage(_ url: URL) -> (image: CGImage, dpi: Double)? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        let dpi = (props?[kCGImagePropertyDPIWidth] as? Double) ?? 72
        return (img, dpi)
    }

    @discardableResult
    static func writePNG(_ image: CGImage, dpi: Double, to url: URL) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return false }
        let props: [CFString: Any] = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        return CGImageDestinationFinalize(dest)
    }

    /// Renders an image into a plain RGBA buffer (row 0 = top row).
    private static func rgba(_ image: CGImage) -> (ctx: CGContext, bytes: UnsafeMutablePointer<UInt8>)? {
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height,
                                  bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return (ctx, data.bindMemory(to: UInt8.self, capacity: image.width * image.height * 4))
    }

    /// Box around the (almost) fully opaque pixels = the window itself,
    /// ignoring the soft shadow. Top-left based pixel coordinates.
    static func opaqueBounds(_ image: CGImage) -> CGRect? {
        guard let buffer = rgba(image) else { return nil }
        let px = buffer.bytes
        let w = image.width, h = image.height
        var minX = w, minY = h, maxX = -1, maxY = -1
        withExtendedLifetime(buffer.ctx) {
            for y in 0..<h {
                let row = y * w * 4
                for x in 0..<w where px[row + x * 4 + 3] >= 250 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// Puts the active and inactive shot on one same-size transparent canvas,
    /// with the window at exactly the same pixel position in both files.
    @discardableResult
    static func alignPair(_ urlA: URL, _ urlB: URL) -> Bool {
        guard let a = loadImage(urlA), let b = loadImage(urlB) else { return false }
        let ia = a.image, ib = b.image

        let boxA = opaqueBounds(ia)
        let boxB = opaqueBounds(ib)

        // Offset of B relative to A so the windows overlap.
        let dx: Int
        let dy: Int
        if let ba = boxA, let bb = boxB {
            dx = Int(ba.minX - bb.minX)
            dy = Int(ba.minY - bb.minY)
        } else { // nothing opaque found → centre them
            dx = (ia.width - ib.width) / 2
            dy = (ia.height - ib.height) / 2
        }

        let ax = max(0, -dx), ay = max(0, -dy)
        let bx = max(0, dx),  by = max(0, dy)
        let canvasW = max(ax + ia.width, bx + ib.width)
        let canvasH = max(ay + ia.height, by + ib.height)

        func render(_ img: CGImage, x: Int, yTop: Int) -> CGImage? {
            guard let ctx = CGContext(data: nil, width: canvasW, height: canvasH,
                                      bitsPerComponent: 8, bytesPerRow: canvasW * 4,
                                      space: img.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.interpolationQuality = .none
            // CG draws from the bottom-left corner, our offsets are from the top.
            let y = canvasH - yTop - img.height
            ctx.draw(img, in: CGRect(x: x, y: y, width: img.width, height: img.height))
            return ctx.makeImage()
        }

        guard let outA = render(ia, x: ax, yTop: ay),
              let outB = render(ib, x: bx, yTop: by) else { return false }
        let okA = writePNG(outA, dpi: a.dpi, to: urlA)
        let okB = writePNG(outB, dpi: b.dpi, to: urlB)
        return okA && okB
    }
}
