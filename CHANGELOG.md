# Changelog

## 1.0.1

### Fixed
- **Monterey (and Big Sur – Sonoma): screenshots came out empty.** The old permission check counted the windows of other apps, but before macOS 14 those show up even without Screen Recording permission. So the warning never appeared and `screencapture` returned only the wallpaper. MacToast now uses `CGPreflightScreenCaptureAccess`, shows the banner, and offers a relaunch button.
- **Sequoia and older: the inactive error "zooms".** Shots were taken after a fixed delay, which could catch a dialog in the middle of its focus or zoom animation. MacToast now keeps capturing until two frames in a row are exactly the same, then saves that frame.
- **Capture Both lined up wrong outside Tahoe.** The inactive image was moved by a hard-coded `-68` pixel offset that only fit Tahoe's shadow. Both images are now lined up by the window's real pixels and saved on a canvas of the same size.
- Inactive captures saved the file twice (two timers wrote the same file).
- Notifications with a `"` in the text broke the AppleScript.
- "Create Error CMD" did nothing when no Scripts folder existed. The folder is now created.
- Hotkeys only worked while MacToast was the front app.

### New
- Global hotkeys (can be turned off): ⌃B, ⌃⇧B, ⌃⌥C, ⌃⌥⌘C.
- Optional Accessibility permission to focus the exact window in apps with several windows.
- A preview of the last screenshot on a checkerboard background, plus an optional "saved" sound.
- Notifications: native mode with the chosen app icon or your own picture in the banner, and a send delay (0–30 s).
- Terminal Runner: `.command`, `.scpt` and `.applescript` support, 6 example presets, auto-selecting the new error window, an option to bring the error to the front, Stop All, an output log, double-click to run, right-click to edit, and an Insert menu in the script creator.
- The save folder and Scripts folder are remembered between launches.
