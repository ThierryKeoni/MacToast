# MacToast

```Current Version: MacToast V1.0.1```

Basically a mix between AeroShot/CPPShot and toxidpp, for the Windows/macOS Crazy Error community.

### Operating system compatibility

MacToast 1.0.1 is built for **macOS 11 Big Sur → macOS 26 Tahoe** (Apple Silicon + Intel).

| macOS | Status |
|---|---|
| Big Sur 11 | Should work, needs testing |
| Monterey 12 | Screenshot bug fixed (missing permission check), needs testing |
| Ventura 13 | Should work, needs testing |
| Sonoma 14 | Should work, needs testing |
| Sequoia 15 | "Inactive error zooms" bug fixed, needs testing |
| Tahoe 26 | ✅ |

_Let me know if you have any issues on your macOS version._

### CRITICAL STEP
Trust the app and allow all the permissions it asks for.
If macOS won't open the app: **System Settings → Privacy & Security → Open Anyway.**

- **Screen Recording** – needed for screenshots. On Big Sur – Sonoma, relaunch MacToast after turning it on (there's a button for it).
- **Notifications** – needed for the Notifications tab (native mode).
- **Accessibility** – optional, lets active screenshots focus the exact window in apps that have several windows.

### Features

**Screenshot tab** – active and inactive transparent window screenshots, with or without shadow, like CPPShot/AeroShot.
- Hotkeys work everywhere: `⌃B` active, `⌃⇧B` inactive, `⌃⌥C` both, `⌃⌥⌘C` both without shadow. If no window is selected, they capture the front window of the app you're in.
- "Capture Both" gives two files with the same size and the window in the same spot, so you can swap them in a video editor.

**Notifications tab** – create your own notifications like notif;. Native mode shows the chosen app icon (or your own picture) in the banner. You can also send with a delay or repeat.

**Terminal Runner tab** – run error scripts so it looks just like a macOS Crazy Error.
- Put `.sh`, `.command`, `.scpt` or `.applescript` files in `~/Desktop/Scripts` (or pick another folder).
- "Add example error presets" fills the folder with 6 ready-made errors (also in the `Presets` folder of this repo).
- The new error window is selected in the Screenshot tab automatically, so you can screenshot it right away.
- "Stop All" closes every running script and its dialogs.

### Building / exporting the app
**On your Mac:** double-click `Export MacToast.command` (needs Xcode). It builds a universal MacToast.app (Apple Silicon + Intel, macOS 11+) and puts `MacToast.app`, a `.dmg` (with the error presets) and a `.zip` in the `Export` folder.
If macOS says the script can't be opened: right-click → Open, or run `chmod +x "Export MacToast.command"` once.

**On GitHub (no Mac needed):** push a tag, e.g. `git tag v1.0.1 && git push origin v1.0.1`. GitHub Actions builds the app and attaches the `.dmg` and `.zip` to the release. You can also start it by hand under Actions → Build MacToast → Run workflow.

The app is ad-hoc signed, so users must click Open Anyway the first time. With a paid Apple Developer account you can sign it properly:
`SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./"Export MacToast.command"`

### What changed in 1.0.1
See [CHANGELOG.md](CHANGELOG.md).

### Have fun with MacToast!
