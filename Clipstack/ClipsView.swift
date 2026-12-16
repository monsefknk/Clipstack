import AppKit
import ClipKit
import SwiftUI

struct ClipsView: View {
    @Environment(ClipboardStore.self) private var store
    @State private var query = ""
    @State private var copiedID: Clip.ID?
    /// ImageRenderer can't draw AppKit-backed views (TextField, ScrollView), so snapshots use plain stacks.
    var staticLayout = false

    var body: some View {
        let clips = store.history.visible(matching: query)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                if staticLayout {
                    Text("Search clipboard history").foregroundStyle(.tertiary).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField("Search clipboard history", text: $query)
                        .textFieldStyle(.plain)
                }
            }
            .padding(10)
            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 8))
            .padding(10)

            Divider()

            if clips.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: query.isEmpty ? "list.clipboard" : "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                    Text(query.isEmpty ? "Copy something to start your history" : "No matches for “\(query)”")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                let rows = VStack(spacing: 2) {
                    ForEach(Array(clips.enumerated()), id: \.element.id) { index, clip in
                        ClipRow(clip: clip, shortcut: index < 9 ? index + 1 : nil, copied: copiedID == clip.id) {
                            store.copy(clip)
                            copiedID = clip.id
                        }
                    }
                }
                .padding(6)
                if staticLayout {
                    rows
                } else {
                    ScrollView { rows }.frame(height: 360)
                }
            }

            Divider()
            HStack {
                Text("\(store.history.clips.count) clips · secrets are never saved")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Clear") { store.clear() }.disabled(store.history.clips.allSatisfy(\.isPinned))
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
            .controlSize(.small)
            .padding(10)
        }
        .frame(width: 380)
    }
}

private struct ClipRow: View {
    @Environment(ClipboardStore.self) private var store
    let clip: Clip
    let shortcut: Int?
    let copied: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon
                VStack(alignment: .leading, spacing: 2) {
                    Text(clip.preview).lineLimit(1).truncationMode(.tail)
                    Text([clip.sourceApp, clip.copiedAt.formatted(.relative(presentation: .named))].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if copied {
                    Label("Copied", systemImage: "checkmark").labelStyle(.iconOnly).foregroundStyle(.green)
                } else if hovering {
                    Button { store.togglePin(clip) } label: { Image(systemName: clip.isPinned ? "pin.slash" : "pin") }
                        .buttonStyle(.borderless).help(clip.isPinned ? "Unpin" : "Pin")
                    Button { store.remove(clip) } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless).help("Delete")
                } else if clip.isPinned {
                    Image(systemName: "pin.fill").foregroundStyle(.orange).font(.caption)
                } else if let shortcut {
                    Text("⌘\(shortcut)").font(.caption.monospaced()).foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(.rect)
            .background(hovering ? Color.accentColor.opacity(0.15) : .clear, in: .rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .keyboardShortcut(shortcut.map { KeyEquivalent(Character(String($0))) } ?? KeyEquivalent("\u{0}"), modifiers: shortcut == nil ? [] : .command)
    }

    @ViewBuilder private var icon: some View {
        let (symbol, tint): (String, Color) = switch clip.kind {
        case .link: ("link", .blue)
        case .color: ("paintpalette.fill", .pink)
        case .code: ("chevron.left.forwardslash.chevron.right", .purple)
        case .number: ("number", .teal)
        case .text: ("text.alignleft", .gray)
        }
        if clip.kind == .color, let swatch = Color(hex: clip.text) {
            RoundedRectangle(cornerRadius: 6).fill(swatch).frame(width: 26, height: 26)
        } else {
            Image(systemName: symbol).foregroundStyle(tint).frame(width: 26, height: 26)
                .background(tint.opacity(0.12), in: .rect(cornerRadius: 6))
        }
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines).dropFirst()
        if s.count == 3 { s = Substring(s.map { "\($0)\($0)" }.joined()) }
        guard s.count == 6, let v = Int(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
}

@MainActor
enum Snapshot {
    static func render(to url: URL) {
        var history = ClipHistory()
        let now = Date.now
        let samples: [(String, String, TimeInterval)] = [
            ("ssh deploy@203.0.113.10", "Terminal", 7200), ("#FF6B35", "Figma", 3000),
            ("func greet(_ name: String) {\n    print(\"Hi, \\(name)\")\n}", "Xcode", 1500),
            ("Meeting moved to Thursday 3pm — same room", "Messages", 900), ("1,280.50", "Numbers", 600),
            ("https://developer.apple.com/documentation/swiftui", "Safari", 120), ("Thanks! I'll send the draft tonight.", "Mail", 20),
        ]
        for (text, app, ago) in samples { history.record(text, source: app, at: now - ago) }
        history.togglePin(history.clips.last!.id)
        let store = ClipboardStore(history: history, watch: false)
        let view = ClipsView(staticLayout: true).environment(store).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}
