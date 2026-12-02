import AppKit
import SwiftUI

struct EntryRow: View {
    let entry: Entry
    let now: Date
    let masked: Bool
    /// Runs after a successful copy, so the popover can close and leave the pasteboard for the app
    /// the code was copied for.
    let onCopied: () -> Void

    @State private var hovered = false
    @State private var copied = false
    @State private var copiedReset: Task<Void, Never>?

    var body: some View {
        let seconds = TOTP.secondsLeft(for: entry, at: now)
        let code = TOTP.code(for: entry, at: now)

        HStack(spacing: 10) {
            Text(entry.name)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(entry.name)
                .frame(maxWidth: .infinity, alignment: .leading)
            CountdownRing(remaining: seconds, period: entry.period)
            Text("\(seconds)s")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 30, alignment: .trailing)
            Button(copied ? "Copied" : display(code)) { copy(code) }
                .buttonStyle(.plain)
                .font(.system(.body, design: .monospaced))
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
        .onHover { hovered = $0 }
        .onChange(of: code) { _ in endCopied() }
        .onDisappear { copiedReset?.cancel() }
    }

    private func display(_ code: String?) -> String {
        guard let code else { return "—" }
        return masked && !hovered ? TOTP.masked(digits: entry.digits) : TOTP.grouped(code)
    }

    private func copy(_ code: String?) {
        guard let code else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(code, forType: .string)
        copied = true
        copiedReset?.cancel()
        copiedReset = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            copied = false
        }
        onCopied()
    }

    /// Clears the "Copied" state early when the code rolls over: the new code was never copied.
    private func endCopied() {
        copiedReset?.cancel()
        copiedReset = nil
        copied = false
    }
}

private struct CountdownRing: View {
    let remaining: Int
    let period: Int

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.25), lineWidth: 3)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 18, height: 18)
    }

    private var fraction: Double {
        guard period > 0 else { return 0 }
        return min(1, max(0, Double(remaining) / Double(period)))
    }
}