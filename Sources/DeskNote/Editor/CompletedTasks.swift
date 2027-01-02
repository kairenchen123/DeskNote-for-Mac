import AppKit

// TextKit may draw glyphs in its own subviews above the editor's draw(_:) pass.
// Cover both the glyphs and the custom checkbox without intercepting a second click.
private final class FadeCover: NSView {
    var color = NSColor.clear
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) { color.setFill(); bounds.fill() }
}

/// Fold paragraphs in TextKit without removing the Markdown or adding an undo step.
final class CompletedTasks: NSObject, NSTextContentStorageDelegate {
    static let delay: TimeInterval = 3
    static let duration: TimeInterval = 0.75
    private static let checkedAt = NSAttributedString.Key("DeskNote.checkedAt")
    private static let folded = NSAttributedString.Key("DeskNote.folded")
    private var timer: Timer?
    private var pending: [Int: TimeInterval] = [:]
    private var covers: [Int: FadeCover] = [:]
    private(set) var hidden = Set<Int>()
    private(set) var expanded = false
    private var loaded = false

    deinit { timer?.invalidate() }

    func textContentManager(_ manager: NSTextContentManager, shouldEnumerate element: NSTextElement,
                            options: NSTextContentManager.EnumerationOptions) -> Bool {
        guard let paragraph = element as? NSTextParagraph, paragraph.attributedString.length > 0 else { return true }
        return paragraph.attributedString.attribute(Self.folded, at: 0, effectiveRange: nil) == nil
    }

    func toggle() { expanded.toggle() }

    // Anchor timestamps to the marker, so typing above it and identical task titles
    // don't restart or transfer another paragraph's countdown.
    func prepare(_ rows: [Markdown.Line], store: NSTextStorage) -> [Int: TimeInterval] {
        timer?.invalidate()
        timer = nil
        for cover in covers.values { cover.removeFromSuperview() }
        covers.removeAll()
        let now = ProcessInfo.processInfo.systemUptime
        var starts: [Int: TimeInterval] = [:]
        for row in rows where row.block.kind == .task(true) {
            let offset = row.range.location
            let start = store.attribute(Self.checkedAt, at: offset, effectiveRange: nil) as? TimeInterval
            starts[offset] = start ?? (loaded ? now : -Self.delay - Self.duration)
        }
        loaded = true
        if starts.isEmpty { expanded = false }
        hidden.removeAll()
        pending.removeAll()
        return starts
    }

    func mark(_ row: Markdown.Line, checkedAt start: TimeInterval, store: NSTextStorage) {
        let offset = row.range.location
        let anchor = NSRange(location: offset, length: 1)
        store.addAttribute(Self.checkedAt, value: start, range: anchor)
        guard !expanded else { return }
        let fade = start + Self.delay
        if ProcessInfo.processInfo.systemUptime >= fade + Self.duration {
            store.addAttribute(Self.folded, value: true, range: anchor)
            hidden.insert(offset)
        } else {
            pending[offset] = fade
        }
    }

    // Sleep until the next fade and repaint only while a task is fading.
    func schedule(in editor: Editor) {
        guard let first = pending.values.min() else { return }
        let wait = first - ProcessInfo.processInfo.systemUptime
        if wait <= 0 && !editor.hasMarkedText() { fade(in: editor) }
        let next = Date().addingTimeInterval(max(1.0 / 30, wait))
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self, weak editor] _ in
            guard let self, let editor else { return }
            if editor.hasMarkedText() || editor.tools.dragging != nil {
                self.schedule(in: editor)
            } else if ProcessInfo.processInfo.systemUptime >= first + Self.duration {
                editor.style()
            } else {
                self.schedule(in: editor)
            }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func fade(in editor: Editor) {
        let now = ProcessInfo.processInfo.systemUptime
        for row in editor.rows {
            guard let start = pending[row.range.location], now > start,
                  let box = editor.markerRect(row), let window = editor.window else { continue }
            let end = editor.firstRect(forCharacterRange: NSRange(location: NSMaxRange(row.range), length: 0),
                                       actualRange: nil)
            let last = editor.convert(window.convertFromScreen(end), from: nil)
            let y = box.midY - 12
            let fraction = min(1, (now - start) / Self.duration)
            let opacity = fraction * fraction * (3 - 2 * fraction)
            let cover = covers[row.range.location] ?? FadeCover()
            if cover.superview == nil {
                editor.addSubview(cover)
                covers[row.range.location] = cover
            }
            cover.frame = NSRect(x: 0, y: y, width: editor.bounds.width, height: max(24, last.maxY - y + 2))
            cover.color = editor.paper.background
            cover.alphaValue = opacity
            cover.needsDisplay = true
        }
    }
}
