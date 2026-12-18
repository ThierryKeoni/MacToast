import SwiftUI
import AppKit

// ─────────────────────────────────────────────────────────────────────────────
// ContentView.swift — MacToast 1.0.1 root view
// Created by Thierry Keoni · rebuilt for Big Sur → Tahoe
// ─────────────────────────────────────────────────────────────────────────────

let macToastVersion = "1.0.1"

struct ContentView: View {
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                tabBtn(0, "Screenshot", "camera.fill")
                tabBtn(1, "Notifications", "bell.badge.fill")
                tabBtn(2, "Terminal Runner", "exclamationmark.triangle.fill")
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            Divider()

            Group {
                if tab == 0 { ScreenshotTab() }
                else if tab == 1 { NotificationsTab() }
                else { TerminalErrorsTab() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 500, height: 680)
        .background(Color(NSColor.windowBackgroundColor))
    }

    @ViewBuilder
    private func tabBtn(_ idx: Int, _ label: String, _ symbol: String) -> some View {
        let on = tab == idx
        Button { tab = idx } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: on ? .semibold : .regular))
                Text(label)
                    .font(.system(size: 12, weight: on ? .semibold : .regular))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(height: 30)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(on ? Color(NSColor.controlAccentColor).opacity(0.13) : Color.clear)
            )
            .foregroundColor(on ? Color(NSColor.controlAccentColor) : .secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(BorderlessButtonStyle())
    }
}
