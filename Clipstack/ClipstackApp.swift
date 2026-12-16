import AppKit
import ClipKit
import SwiftUI

@main
struct ClipstackApp: App {
    @State private var store = ClipboardStore()

    init() {
        // `Clipstack -snapshot out.png` renders the popover with sample data (used for the README).
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-snapshot"), i + 1 < args.count {
            MainActor.assumeIsolated { Snapshot.render(to: URL(filePath: args[i + 1])) }
            exit(0)
        }
    }

    var body: some Scene {
        MenuBarExtra("Clipstack", systemImage: "list.clipboard") {
            ClipsView().environment(store)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Watches the system pasteboard and keeps the history on disk.
@MainActor
@Observable
final class ClipboardStore {
    private(set) var history: ClipHistory
    private var lastChangeCount = NSPasteboard.general.changeCount
    private var timer: Timer?
    private let fileURL: URL

    init(history: ClipHistory? = nil, watch: Bool = true) {
        let folder = URL.applicationSupportDirectory.appending(path: "Clipstack", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        fileURL = folder.appending(path: "history.json")
        self.history = history
            ?? (try? JSONDecoder().decode(ClipHistory.self, from: Data(contentsOf: fileURL)))
            ?? ClipHistory()
        guard watch else { return }
        // The pasteboard has no change notification, so poll its change counter (cheap).
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

    private func poll() {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount
        guard let text = pasteboard.string(forType: .string) else { return }
        let types = Set((pasteboard.types ?? []).map(\.rawValue))
        let source = NSWorkspace.shared.frontmostApplication?.localizedName
        if history.record(text, types: types, source: source) { save() }
    }

    func copy(_ clip: Clip) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(clip.text, forType: .string)
        lastChangeCount = NSPasteboard.general.changeCount
        history.record(clip.text, source: clip.sourceApp)
        save()
    }

    func togglePin(_ clip: Clip) { history.togglePin(clip.id); save() }
    func remove(_ clip: Clip) { history.remove(clip.id); save() }
    func clear() { history.clearUnpinned(); save() }

    private func save() {
        try? JSONEncoder().encode(history).write(to: fileURL, options: .atomic)
    }
}
