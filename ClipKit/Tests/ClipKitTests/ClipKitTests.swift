import Foundation
import Testing
@testable import ClipKit

@Suite struct HistoryTests {
    @Test func newestFirstAndNoDuplicates() {
        var h = ClipHistory()
        h.record("a"); h.record("b"); h.record("a")
        #expect(h.clips.map(\.text) == ["a", "b"])
    }

    @Test func skipsBlankAndSecretCopies() {
        var h = ClipHistory()
        let blank = h.record("   \n")
        let secret = h.record("hunter2", types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"])
        #expect(!blank && !secret)
        #expect(h.clips.isEmpty)
    }

    @Test func limitKeepsPinned() {
        var h = ClipHistory(limit: 3)
        h.record("keep")
        h.togglePin(h.clips[0].id)
        for i in 0..<10 { h.record("item \(i)") }
        #expect(h.clips.count == 3)
        #expect(h.clips.contains { $0.text == "keep" && $0.isPinned })
        #expect(h.clips.first?.text == "item 9")
    }

    @Test func recopyingAPinnedClipKeepsItPinned() {
        var h = ClipHistory()
        h.record("x"); h.togglePin(h.clips[0].id); h.record("y"); h.record("x")
        #expect(h.clips[0].text == "x" && h.clips[0].isPinned)
    }

    @Test func visibleListsPinnedFirstAndSearches() {
        var h = ClipHistory()
        h.record("Café order #12"); h.record("meeting notes"); h.record("https://swift.org")
        h.togglePin(h.clips.last!.id)
        #expect(h.visible().first?.text == "Café order #12")
        #expect(h.visible(matching: "cafe 12").map(\.text) == ["Café order #12"])
        #expect(h.visible(matching: "nothing").isEmpty)
    }

    @Test func clearKeepsPins() {
        var h = ClipHistory()
        h.record("a"); h.record("b"); h.togglePin(h.clips[0].id)
        h.clearUnpinned()
        #expect(h.clips.map(\.text) == ["b"])
    }

    @Test func roundTripsThroughJSON() throws {
        var h = ClipHistory(limit: 7); h.record("hello")
        let decoded = try JSONDecoder().decode(ClipHistory.self, from: JSONEncoder().encode(h))
        #expect(decoded == h)
    }
}

@Suite struct ClipTests {
    @Test(arguments: [("https://apple.com", Clip.Kind.link), ("#FF8800", .color), ("1,234.5", .number),
                      ("func a() {\n}", .code), ("hello world", .text), ("https://a.com and more", .text)])
    func kinds(text: String, kind: Clip.Kind) {
        #expect(Clip(text: text).kind == kind)
    }

    @Test func previewCollapsesWhitespace() {
        #expect(Clip(text: "a\n\n   b\tc").preview == "a b c")
        #expect(Clip(text: String(repeating: "x", count: 200)).preview.count == 80)
    }
}
