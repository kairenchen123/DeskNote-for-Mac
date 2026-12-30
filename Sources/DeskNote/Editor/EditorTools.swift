import AppKit

extension Markdown {
    /// Only reorder line bodies. The separators (including CRLF and final newline) stay intact.
    static func move(_ text: NSString, from index: Int, before boundary: Int) -> Change? {
        let lines = lines(text)
        guard lines.indices.contains(index), (0...lines.count).contains(boundary),
              boundary != index, boundary != index + 1 else { return nil }
        let first = min(index, boundary)
        let last = max(index, boundary - 1)
        let subset = Array(lines[first...last])
        var values = subset.map { text.substring(with: $0.range) }
        let source = values.remove(at: index - first)
        values.insert(source, at: boundary < index ? 0 : values.count)
        var result = values[0]
        for i in 1..<subset.count {
            let start = NSMaxRange(subset[i - 1].range)
            result += text.substring(with: NSRange(location: start, length: subset[i].range.location - start))
            result += values[i]
        }
        return Change(range: NSUnionRange(lines[first].range, lines[last].range), text: result)
    }

    static func wrap(_ text: NSString, range: NSRange, marker: String) -> Change? {
        guard range.length > 0, NSMaxRange(range) <= text.length else { return nil }
        let value = text.substring(with: range)
        guard value.rangeOfCharacter(from: .newlines) == nil else { return nil }
        let n = marker.utf16.count
        if range.location >= n, NSMaxRange(range) + n <= text.length,
           text.substring(with: NSRange(location: range.location - n, length: n)) == marker,
           text.substring(with: NSRange(location: NSMaxRange(range), length: n)) == marker {
            return Change(range: NSRange(location: range.location - n, length: range.length + 2*n), text: value)
        }
        if range.length > n * 2 && value.hasPrefix(marker) && value.hasSuffix(marker) {
            return Change(range: range, text: String(value.dropFirst(n).dropLast(n)))
        }
        return Change(range: range, text: marker + value + marker)
    }
}

final class EditorTools {
    var bar: NSStackView?
    var tracking: NSTrackingArea?
    var hover: Int?
    var dragging: Int?
    var boundary: Int?
    var slashAt: Int?
    var presentCommands: (NSMenu, NSPoint) -> Void = { menu, point in
        menu.popUp(positioning: nil, at: point, in: nil)
    }
    static let commands = [
        ("待办事项", "checklist", "- [ ] "), ("一级标题", "textformat.size.larger", "# "),
        ("二级标题", "textformat.size.smaller", "## "), ("无序列表", "list.bullet", "- "),
        ("有序列表", "list.number", "1. "), ("引用", "text.quote", "> "), ("分隔线", "minus", "---\n")
    ]
    static let formats = [("加粗", "bold", "**"), ("删除线", "strikethrough", "~~"), ("行内代码", "chevron.left.forwardslash.chevron.right", "\u{60}")]
}

extension Editor {
    func installTools() {
        NotificationCenter.default.addObserver(self, selector: #selector(selectionChanged),
            name: NSTextView.didChangeSelectionNotification, object: self)
    }

    func suggestCommand(at location: Int) {
        tools.slashAt = location
        DispatchQueue.main.async { [weak self] in
            guard let self, self.validSlash(at: location), self.window?.firstResponder === self else { return }
            let menu = NSMenu(title: "插入")
            for (i, option) in EditorTools.commands.enumerated() {
                let item = menu.addItem(withTitle: option.0, action: #selector(self.chooseCommand(_:)), keyEquivalent: "")
                item.target = self
                item.tag = i
                item.image = NSImage(systemSymbolName: option.1, accessibilityDescription: nil)
            }
            let pos = self.firstRect(forCharacterRange: self.selectedRange(), actualRange: nil)
            self.tools.presentCommands(menu, NSPoint(x: pos.minX, y: pos.minY - 4))
            self.tools.slashAt = nil
        }
    }

    private func validSlash(at location: Int) -> Bool {
        guard !hasMarkedText(), tools.slashAt == location, location < (string as NSString).length,
              selectedRange() == NSRange(location: location + 1, length: 0) else { return false }
        return (string as NSString).character(at: location) == 47
    }

    @objc private func chooseCommand(_ item: NSMenuItem) {
        guard let location = tools.slashAt, validSlash(at: location) else { return }
        apply(.init(range: .init(location: location, length: 1), text: EditorTools.commands[item.tag].2))
    }

    @objc func selectionChanged() {
        tools.bar?.isHidden = true
        guard selectedRange().length > 0, !hasMarkedText(), tools.dragging == nil else { return }
        DispatchQueue.main.async { [weak self] in self?.positionBar() }
    }

    private func positionBar() {
        let range = selectedRange()
        guard range.length > 0, NSMaxRange(range) <= (string as NSString).length,
              let w = window, w.isKeyWindow, w.firstResponder === self, !hasMarkedText(),
              (string as NSString).substring(with: range).rangeOfCharacter(from: .newlines) == nil else { return }
        if tools.bar == nil {
            let bar = NSStackView()
            bar.wantsLayer = true
            bar.layer?.cornerRadius = 9
            bar.layer?.borderWidth = 1
            bar.spacing = 2
            bar.edgeInsets = NSEdgeInsets(top: 3, left: 5, bottom: 3, right: 5)
            for (i, action) in EditorTools.formats.enumerated() {
                let b = NSButton(image: NSImage(systemSymbolName: action.1, accessibilityDescription: action.0) ?? NSImage(),
                                 target: self, action: #selector(formatSelection(_:)))
                b.isBordered = false
                b.tag = i
                b.toolTip = action.0
                b.widthAnchor.constraint(equalToConstant: 29).isActive = true
                b.heightAnchor.constraint(equalToConstant: 25).isActive = true
                bar.addArrangedSubview(b)
            }
            tools.bar = bar
            addSubview(bar)
        }
        guard let bar = tools.bar else { return }
        bar.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        bar.layer?.borderColor = NSColor.separatorColor.cgColor
        let rect = convert(w.convertFromScreen(firstRect(forCharacterRange: range, actualRange: nil)), from: nil)
        let v = visibleRect
        let x = max(v.minX + 4, min(rect.midX - 51, v.maxX - 106))
        let y = rect.minY - 36 < v.minY ? rect.maxY + 4 : rect.minY - 36
        bar.frame = NSRect(x: x, y: y, width: 102, height: 31)
        bar.isHidden = false
    }

    @objc private func formatSelection(_ sender: NSButton) { formatInline(EditorTools.formats[sender.tag].2) }

    func formatInline(_ marker: String) {
        guard !hasMarkedText(), let change = Markdown.wrap(string as NSString, range: selectedRange(), marker: marker) else { return }
        apply(change)
        let pad = change.text.utf16.count > change.range.length ? marker.utf16.count : 0
        setSelectedRange(.init(location: change.range.location + pad, length: change.text.utf16.count - 2 * pad))
    }

    func trackHandles() {
        if let old = tools.tracking { removeTrackingArea(old) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseMoved, .mouseEnteredAndExited],
                                  owner: self, userInfo: nil)
        tools.tracking = area
        addTrackingArea(area)
    }

    func rowAt(_ point: NSPoint) -> Int? {
        guard !hasMarkedText(), !rows.isEmpty else { return nil }
        let index = characterIndexForInsertion(at: point)
        return rows.lastIndex { $0.range.location <= index }
    }

    func drawHandles() {
        if let i = tools.hover, rows.indices.contains(i), let rect = markerRect(rows[i]) {
            paper.secondary.setFill()
            for x in [CGFloat(6), 10] {
                for y in [-4, 0, 4] {
                    NSBezierPath(ovalIn: .init(x: x, y: rect.midY + CGFloat(y) - 1, width: 2, height: 2)).fill()
                }
            }
        }
        if let i = tools.boundary, !rows.isEmpty, i <= rows.count,
           let rect = markerRect(rows[min(i, rows.count - 1)]) {
            paper.accent.setFill()
            let y = i == rows.count ? rect.maxY + 4 : rect.minY - 4
            NSRect(x: 17, y: y, width: bounds.width - 36, height: 2).fill()
        }
    }
}
