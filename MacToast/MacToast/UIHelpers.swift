import SwiftUI
import AppKit

// ─────────────────────────────────────────────────────────────────────────────
// UIHelpers.swift — shared look (same style as MacToast 1.0.0).
// Only uses SwiftUI that exists on macOS 11 Big Sur.
// ─────────────────────────────────────────────────────────────────────────────

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
            .foregroundColor(.secondary)
            .tracking(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FilledButton: ButtonStyle {
    var color: Color
    var wide: Bool = true
    func makeBody(configuration: Configuration) -> some View {
        FilledButtonBody(configuration: configuration, color: color, wide: wide)
    }
}

private struct FilledButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let color: Color
    let wide: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .padding(.vertical, 9)
            .padding(.horizontal, 14)
            .frame(maxWidth: wide ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(color.opacity(configuration.isPressed ? 0.70 : 1.0))
            )
            .foregroundColor(.white)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.07), value: configuration.isPressed)
    }
}

struct CardBox<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(NSColor.controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color(NSColor.separatorColor).opacity(0.55), lineWidth: 1)
            )
    }
}

/// Orange "permission needed" banner.
struct PermissionBanner<Buttons: View>: View {
    let symbol: String
    let title: String
    let text: String
    var color: Color = .orange
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .foregroundColor(color)
                .font(.system(size: 18))
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(text)
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) { buttons() }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(color.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(color.opacity(0.30), lineWidth: 1)
                )
        )
    }
}

/// Grey/white checkerboard so you can see the transparency of a screenshot.
struct Checkerboard: View {
    private static let tile: NSImage = {
        let size: CGFloat = 4
        return NSImage(size: NSSize(width: size * 2, height: size * 2), flipped: false) { _ in
            NSColor(white: 0.93, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: size * 2, height: size * 2).fill()
            NSColor(white: 0.78, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: size, height: size).fill()
            NSRect(x: size, y: size, width: size, height: size).fill()
            return true
        }
    }()
    var body: some View {
        Image(nsImage: Checkerboard.tile).resizable(resizingMode: .tile)
    }
}

/// Returns `preferred` if this macOS knows that SF Symbol, otherwise `fallback`
/// (many symbols don't exist on Big Sur / Monterey).
func sfSymbol(_ preferred: String, fallback: String) -> String {
    NSImage(systemSymbolName: preferred, accessibilityDescription: nil) != nil ? preferred : fallback
}
