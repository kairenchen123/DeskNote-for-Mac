import AppKit

/// Keep Markdown as the single source of truth, including for paste, undo and copy.
final class Editor: NSTextView {
    var changed: ((String, Int, Int) -> Void)?
    var paper = Paper.all[0]
    private(set) var rows: [Markdown.Line] = []
    let tools = EditorTools()
    let completed = CompletedTasks()
    private var styling = false
    private let bodyFont = NSFont.systemFont(ofSize: 15)
    private let tiny = NSFont.systemFont(ofSize: 0.01)
    private let collapsedParagraph: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.maximumLineHeight = 0.01
        style.lineBreakMode = .byClipping
        return style
    }()
    private static let inline = try! NSRegularExpression(pattern: #"\*\*([^*\n]+)\*\*|~~([^~\n]+)~~|\x60([^\x60\n]+)\x60"#)

    func configure(_ note: Note) {
        installTools()
        paper = .at(note.color)
        isRichText = false
        allowsUndo = true
        drawsBackground = false
        isHorizontallyResizable = false
        isVerticallyResizable = true
        autoresizingMask = [.width]
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textContainer?.widthTracksTextView = true
        textContainer?.lineFragmentPadding = 0
        textContainerInset = NSSize(width: 19, height: 6)
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        setAccessibilityLabel("便签正文")
        textContentStorage?.delegate = completed
        string = note.markdown
        setSelectedRange(NSRange(location: (string as NSString).length, length: 0))
        style()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func didChangeText() {
        super.didChangeText()
        guard !hasMarkedText(), !styling else { return }
        style()
    }

    private func paragraph(_ indent: CGFloat = 0, spacing: CGFloat = 5) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 2
        p.paragraphSpacing = spacing
        p.minimumLineHeight = 21
        p.headIndent = indent
        p.firstLineHeadIndent = indent
        return p
    }

    func style() {
        guard !styling, !hasMarkedText(), let store = textStorage else { return }
        styling = true
        defer { styling = false }
        let source = string as NSString
        rows = Markdown.lines(source)
        var done = 0, total = 0
        let base: [NSAttributedString.Key: Any] = [.font: bodyFont, .foregroundColor: paper.ink,
                                                  .paragraphStyle: paragraph()]
        insertionPointColor = paper.accent
        let previousHidden = completed.hidden
        let starts = completed.prepare(rows, store: store)
        store.beginEditing()
        store.setAttributes(base, range: NSRange(location: 0, length: source.length))
        for row in rows {
            let r = row.range
            var hide = true
            switch row.block.kind {
            case .heading(let level):
                let size: CGFloat = level == 1 ? 22 : (level == 2 ? 19 : 16)
                store.addAttributes([.font: NSFont.systemFont(ofSize: size, weight: .semibold),
                                     .paragraphStyle: paragraph(spacing: 8)], range: r)
            case .task(let checked):
                total += 1
                store.addAttribute(.paragraphStyle, value: paragraph(25), range: r)
                if checked {
                    done += 1
                    if let start = starts[r.location] { completed.mark(row, checkedAt: start, store: store) }
                    if completed.hidden.contains(r.location) {
                        // TextKit can still render a folded paragraph. Hide its whole
                        // line, including the terminator, before applying inline styles.
                        let line = source.lineRange(for: r)
                        conceal(line, in: store)
                        store.addAttribute(.paragraphStyle, value: collapsedParagraph, range: line)
                        continue
                    }
                    store.addAttributes([.strikethroughStyle: NSUnderlineStyle.single.rawValue,
                                         .foregroundColor: paper.secondary], range: row.body)
                }
            case .bullet:
                store.addAttribute(.paragraphStyle, value: paragraph(20), range: r)
            case .quote:
                store.addAttributes([.paragraphStyle: paragraph(14), .foregroundColor: paper.secondary], range: r)
            case .numbered:
                hide = false
                store.addAttribute(.foregroundColor, value: paper.accent, range: row.marker)
            case .divider: break
            case .text: hide = false
            }
            if hide { conceal(row.marker, in: store) }
            if row.body.length > 0 {
                for hit in Self.inline.matches(in: string, range: row.body) {
                    let span = hit.range
                    let n = hit.range(at: 3).location != NSNotFound ? 1 : 2
                    if n == 1 {
                        store.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular),
                                             .backgroundColor: paper.rule], range: hit.range(at: 3))
                    } else if hit.range(at: 1).location != NSNotFound {
                        let size = (store.attribute(.font, at: span.location, effectiveRange: nil) as? NSFont)?.pointSize ?? 15
                        store.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: size), range: hit.range(at: 1))
                    } else {
                        store.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: hit.range(at: 2))
                    }
                    conceal(NSRange(location: span.location, length: n), in: store)
                    conceal(NSRange(location: NSMaxRange(span) - n, length: n), in: store)
                }
            }
        }
        store.endEditing()
        if previousHidden != completed.hidden {
            if let storage = textContentStorage { textLayoutManager?.invalidateLayout(for: storage.documentRange) }
            tools.hover = nil
            moveCaretOutsideFold()
        }
        completed.schedule(in: self)
        typingAttributes = base
        needsDisplay = true
        changed?(string, done, total)
    }

    func toggleCompleted() {
        if hasMarkedText() { unmarkText() }
        completed.toggle()
        style()
    }

    private func moveCaretOutsideFold() {
        let caret = selectedRange()
        guard caret.length == 0, !completed.hidden.isEmpty,
              let index = rows.lastIndex(where: { $0.range.location <= caret.location }),
              completed.hidden.contains(rows[index].range.location),
              caret.location <= NSMaxRange(rows[index].range) else { return }
        let visible = rows.filter { !completed.hidden.contains($0.range.location) }
        let next = visible.first(where: { $0.range.location > caret.location })
        let position = next?.start ?? visible.last.map { NSMaxRange($0.range) } ?? 0
        setSelectedRange(NSRange(location: position, length: 0))
    }

    private var allFolded: Bool {
        guard let last = rows.last else { return false }
        return completed.hidden.count == rows.count && NSMaxRange(last.range) == string.utf16.count
    }

    // If the last paragraph is folded too, create a visible line for new input.
    private func beginVisibleLine(_ text: String = "") {
        super.insertText("\n" + text, replacementRange: NSRange(location: string.utf16.count, length: 0))
        setSelectedRange(NSRange(location: string.utf16.count, length: 0))
    }

    // A range in the text storage may span more paragraphs than the user can see.
    // Reveal them before permitting a deletion or replacement across a folded row.
    override func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool {
        if !completed.hidden.isEmpty, range.length > 0, replacementString != nil,
           undoManager?.isUndoing != true, undoManager?.isRedoing != true {
            for row in rows where completed.hidden.contains(row.range.location) {
                if NSEqualRanges(range, row.marker), replacementString == "- [ ] " { continue }
                if range.location <= NSMaxRange(row.range) && NSMaxRange(range) >= row.range.location {
                    toggleCompleted()
                    return false
                }
            }
        }
        return super.shouldChangeText(in: range, replacementString: replacementString)
    }

    override func paste(_ sender: Any?) {
        if allFolded, let text = NSPasteboard.general.string(forType: .string), !text.isEmpty {
            beginVisibleLine(text)
        } else {
            super.paste(sender)
        }
    }

    override func setMarkedText(_ text: Any, selectedRange: NSRange, replacementRange: NSRange) {
        if allFolded && !hasMarkedText() {
            beginVisibleLine()
            super.setMarkedText(text, selectedRange: selectedRange, replacementRange: self.selectedRange())
        } else {
            super.setMarkedText(text, selectedRange: selectedRange, replacementRange: replacementRange)
        }
    }

    private func conceal(_ range: NSRange, in store: NSTextStorage) {
        store.addAttributes([.foregroundColor: NSColor.clear, .font: tiny], range: range)
    }

    // firstRect uses screen coordinates. Convert back into the scrolling document view.
    func markerRect(_ row: Markdown.Line) -> NSRect? {
        guard let window, !completed.hidden.contains(row.range.location) else { return nil }
        let screen = firstRect(forCharacterRange: NSRange(location: row.start, length: 0), actualRange: nil)
        guard screen.height > 0 else { return nil }
        let caret = convert(window.convertFromScreen(screen), from: nil)
        return NSRect(x: textContainerOrigin.x, y: (caret.midY - 8).rounded(), width: 16, height: 16)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty && !hasMarkedText() {
            ("写点什么…" as NSString).draw(at: NSPoint(x: textContainerOrigin.x + 2, y: textContainerOrigin.y),
                                      withAttributes: [.font: bodyFont, .foregroundColor: paper.secondary])
        }
        guard !hasMarkedText() else { return }
        if allFolded {
            ("已全部完成，点右下角查看" as NSString).draw(at: NSPoint(x: textContainerOrigin.x + 2, y: textContainerOrigin.y),
                                               withAttributes: [.font: bodyFont, .foregroundColor: paper.secondary])
        }
        drawHandles()
        for row in rows {
            switch row.block.kind {
            case .task, .bullet, .quote, .divider: break
            default: continue
            }
            guard let box = markerRect(row), dirtyRect.minY <= box.maxY + 4, dirtyRect.maxY >= box.minY - 4 else { continue }
            paper.accent.setFill()
            switch row.block.kind {
            case .task(let done):
                let path = NSBezierPath(roundedRect: box.insetBy(dx: 0.75, dy: 0.75), xRadius: 4, yRadius: 4)
                if done {
                    path.fill()
                    let check = NSBezierPath()
                    check.move(to: .init(x: box.minX + 4, y: box.minY + 8))
                    check.line(to: .init(x: box.minX + 7, y: box.minY + 11))
                    check.line(to: .init(x: box.minX + 12, y: box.minY + 5))
                    check.lineWidth = 1.8
                    check.lineCapStyle = .round
                    check.lineJoinStyle = .round
                    paper.background.setStroke()
                    check.stroke()
                } else {
                    paper.secondary.setStroke()
                    path.lineWidth = 1.4
                    path.stroke()
                }
            case .bullet: NSBezierPath(ovalIn: box.insetBy(dx: 5.5, dy: 5.5)).fill()
            case .quote: NSRect(x: box.minX, y: box.minY - 2, width: 3, height: 20).fill()
            case .divider:
                paper.rule.setFill()
                NSRect(x: box.minX, y: box.midY, width: bounds.width - box.minX * 2, height: 1).fill()
            default: break
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackHandles()
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let i = p.x < 46 ? rowAt(p) : nil
        if tools.hover != i { tools.hover = i; needsDisplay = true }
        super.mouseMoved(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        tools.hover = nil
        needsDisplay = true
        super.mouseExited(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard tools.dragging != nil else { super.mouseDragged(with: event); return }
        autoscroll(with: event)
        let p = convert(event.locationInWindow, from: nil)
        if let i = rowAt(p), let box = markerRect(rows[i]) {
            tools.boundary = i + (p.y > box.midY ? 1 : 0)
            needsDisplay = true
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let source = tools.dragging else { super.mouseUp(with: event); return }
        let dest = tools.boundary
        tools.dragging = nil
        tools.boundary = nil
        needsDisplay = true
        if let dest, let change = Markdown.move(string as NSString, from: source, before: dest) { apply(change) }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if point.x < 15, let i = rowAt(point), let box = markerRect(rows[i]), abs(point.y - box.midY) < 12 {
            tools.dragging = i
            tools.hover = i
            tools.bar?.isHidden = true
            return
        }
        if !hasMarkedText(), point.x <= textContainerOrigin.x + 21 {
            for row in rows {
                if let edit = Markdown.toggle(row), let box = markerRect(row),
                   box.insetBy(dx: -4, dy: -4).contains(point) {
                    apply(edit, keepingSelection: true)
                    return
                }
            }
        }
        super.mouseDown(with: event)
    }

    func apply(_ edit: Markdown.Change, keepingSelection: Bool = false) {
        let old = selectedRange()
        breakUndoCoalescing()
        insertText(edit.text, replacementRange: edit.range)
        if keepingSelection {
            func shift(_ i: Int) -> Int {
                if i < edit.range.location { return i }
                return max(NSMaxRange(edit.range), i) + edit.text.utf16.count - edit.range.length
            }
            let start = shift(old.location)
            setSelectedRange(NSRange(location: start, length: shift(NSMaxRange(old)) - start))
        }
        breakUndoCoalescing()
    }

    func toggleTask(_ row: Markdown.Line) {
        guard !hasMarkedText(), let edit = Markdown.toggle(row) else { return }
        apply(edit, keepingSelection: true)
    }

    func format(_ prefix: String) {
        if hasMarkedText() { unmarkText() }
        if allFolded { beginVisibleLine() }
        let row = Markdown.line(string as NSString, at: selectedRange().location)
        apply(Markdown.format(row, with: prefix), keepingSelection: true)
        window?.makeFirstResponder(self)
    }

    override func insertNewline(_ sender: Any?) {
        if !hasMarkedText() && allFolded { beginVisibleLine(); return }
        if !hasMarkedText(), let edit = Markdown.enter(string as NSString, selection: selectedRange()) {
            apply(edit)
        } else { super.insertNewline(sender) }
    }

    override func deleteBackward(_ sender: Any?) {
        if allFolded && !hasMarkedText() { return }
        let sel = selectedRange()
        let row = Markdown.line(string as NSString, at: sel.location)
        if !hasMarkedText(), sel.length == 0, row.block.length > 0, sel.location == row.start {
            apply(.init(range: row.marker, text: ""))
        } else { super.deleteBackward(sender) }
    }

    override func insertText(_ input: Any, replacementRange: NSRange) {
        let value = (input as? NSAttributedString)?.string ?? input as? String
        if !hasMarkedText(), allFolded, let value, !value.isEmpty, replacementRange.length == 0 {
            beginVisibleLine(value)
            return
        }
        let sel = selectedRange()
        let slash = !hasMarkedText() && value == "/" && sel.length == 0 &&
            Markdown.line(string as NSString, at: sel.location).range.location == sel.location
        super.insertText(input, replacementRange: replacementRange)
        if slash { suggestCommand(at: sel.location) }
    }

    override func keyDown(with event: NSEvent) {
        if !hasMarkedText(), event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "b", selectedRange().length > 0 {
            formatInline("**")
            return
        }
        if !hasMarkedText(), event.modifierFlags.contains(.command), event.keyCode == 36 {
            if allFolded { format("- [ ] "); return }
            let row = Markdown.line(string as NSString, at: selectedRange().location)
            if let change = Markdown.toggle(row) { apply(change, keepingSelection: true) }
            else { format("- [ ] ") }
            return
        }
        super.keyDown(with: event)
    }
}
