import AppKit

final class NoteWindow: NSWindow {
    // Keep inactive desktop notes immediately above Finder's icons.
    static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    func applyDesktopScope(_ scope: DesktopScope, pinned: Bool) {
        var behavior: NSWindow.CollectionBehavior = [.ignoresCycle]
        switch scope {
        case .current:
            // Participate in the owning Space's transition, even at desktop or floating level.
            behavior.insert(.managed)
        case .all:
            behavior.formUnion([.canJoinAllSpaces, .stationary])
            if !pinned { behavior.formUnion([.fullScreenAuxiliary, .canJoinAllApplications]) }
        }
        if collectionBehavior != behavior { collectionBehavior = behavior }
    }

    func applyPlacement(pinned: Bool, scope: DesktopScope) {
        if !pinned && level != Self.desktopLevel { level = Self.desktopLevel }
        applyDesktopScope(scope, pinned: pinned)
        if pinned && level != .floating { level = .floating }
    }

    // Key-window notifications can also come from macOS restoring a Space.
    // Only a user gesture or an explicit open should raise a desktop note.
    func raiseForEditing() {
        if level == Self.desktopLevel { level = .normal }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { raiseForEditing() }
        super.sendEvent(event)
    }
}

private final class Grip: NSView {
    var tint = NSColor.secondaryLabelColor
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    private var anchor = NSPoint.zero
    override func mouseDown(with event: NSEvent) {
        anchor = event.locationInWindow
    }
    override func mouseDragged(with event: NSEvent) {
        guard let w = window else { return }
        let point = w.convertPoint(toScreen: event.locationInWindow)
        let proposed = NSRect(x: point.x - anchor.x, y: point.y - anchor.y,
                              width: w.frame.width, height: w.frame.height)
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? w.screen
        w.setFrameOrigin(w.constrainFrameRect(proposed, to: screen).origin)
    }
    override func draw(_ rect: NSRect) {
        tint.withAlphaComponent(0.18).setFill()
        let x = bounds.midX - 17
        NSBezierPath(roundedRect: NSRect(x: x, y: bounds.midY - 2, width: 34, height: 4), xRadius: 2, yRadius: 2).fill()
    }
}

private final class Sheet: NSView {
    var paper = Paper.all[0]
    var reveal: ((Bool) -> Void)?
    private var area: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let tracking = NSTrackingArea(rect: bounds, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
                                      owner: self, userInfo: nil)
        addTrackingArea(tracking)
        area = tracking
    }
    override func mouseEntered(with event: NSEvent) { reveal?(true) }
    override func mouseExited(with event: NSEvent) { reveal?(false) }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
    override func draw(_ rect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 19, yRadius: 19)
        paper.background.setFill()
        path.fill()
        paper.rule.setStroke()
        path.stroke()
    }
}

private final class ResizeHandle: NSView {
    var tint = NSColor.secondaryLabelColor
    override func draw(_ dirtyRect: NSRect) {
        tint.withAlphaComponent(0.34).setStroke()
        for size in [CGFloat(5), 10] {
            let path = NSBezierPath()
            path.move(to: .init(x: bounds.width - 9 - size, y: 9))
            path.line(to: .init(x: bounds.width - 9, y: 9 + size))
            path.lineCapStyle = .round
            path.lineWidth = 1.5
            path.stroke()
        }
    }
    private var start = NSPoint.zero
    private var original = NSRect.zero
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        start = window?.convertPoint(toScreen: event.locationInWindow) ?? .zero
        original = window?.frame ?? .zero
    }
    override func mouseDragged(with event: NSEvent) {
        guard let w = window else { return }
        let p = w.convertPoint(toScreen: event.locationInWindow)
        let width = max(w.minSize.width, original.width + p.x - start.x)
        let height = max(w.minSize.height, original.height - p.y + start.y)
        w.setFrame(.init(x: original.minX, y: original.maxY - height, width: width, height: height), display: true)
    }
}

final class NoteController: NSWindowController, NSWindowDelegate {
    let note: Note
    var desktopScope: DesktopScope {
        didSet {
            guard oldValue != desktopScope else { return }
            (window as? NoteWindow)?.applyDesktopScope(desktopScope, pinned: note.pinned)
        }
    }
    let editor = Editor(usingTextLayoutManager: true)
    private let sheet = Sheet()
    private let grip = Grip()
    private let handle = ResizeHandle()
    private let scroll = NSScrollView()
    private let progress = NSButton()
    private let top = NSStackView()
    private let bottom = NSStackView()
    private var pinButton = NSButton()
    private var hovering = false
    private var buttons: [NSButton] = []
    private let history = UndoManager()
    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { history }
    var onEdit: (() -> Void)?
    var onNew: (() -> Void)?
    var onArchive: (() -> Void)?
    var onWidget: (() -> Void)?
    var onDelete: (() -> Void)?

    init(note: Note, origin: NSPoint, desktopScope: DesktopScope = .current) {
        self.note = note
        self.desktopScope = desktopScope
        let w = NoteWindow(contentRect: NSRect(origin: origin, size: NSSize(width: 354, height: 310)),
                           styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        super.init(window: w)
        w.isReleasedWhenClosed = false
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.acceptsMouseMovedEvents = true
        w.isRestorable = false
        w.isExcludedFromWindowsMenu = true
        w.minSize = NSSize(width: 255, height: 175)
        w.animationBehavior = .none
        w.hidesOnDeactivate = false
        w.applyPlacement(pinned: note.pinned, scope: desktopScope)
        if !note.frame.isEmpty {
            let rect = NSRectFromString(note.frame)
            if rect.width >= w.minSize.width, rect.height >= w.minSize.height {
                w.setFrame(rect, display: false)
            }
        }
        keepOnScreen()
        w.contentView = sheet
        w.title = note.name
        sheet.reveal = { [weak self] inside in self?.hovering = inside; self?.updateChrome() }
        top.spacing = 1
        bottom.spacing = 3
        pinButton = button("pin", "始终置顶", #selector(pin))
        top.addArrangedSubview(pinButton)
        top.addArrangedSubview(button("ellipsis", "更多操作", #selector(more(_:))))
        bottom.addArrangedSubview(button("textformat.size", "标题", #selector(heading)))
        bottom.addArrangedSubview(button("list.bullet", "无序列表", #selector(bullet)))
        bottom.addArrangedSubview(button("checklist", "待办事项  ⌘↩", #selector(task)))
        bottom.addArrangedSubview(button("paintpalette", "更换纸张颜色", #selector(colors(_:))))
        let plus = button("plus", "新建便签  ⌘N", #selector(newNote))
        progress.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        progress.isBordered = false
        progress.bezelStyle = .regularSquare
        progress.imagePosition = .imageTrailing
        progress.target = self
        progress.action = #selector(toggleCompleted)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.borderType = .noBorder
        scroll.horizontalScrollElasticity = .none
        for v in [grip, plus, top, bottom, handle, progress, scroll] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            sheet.addSubview(v)
        }
        NSLayoutConstraint.activate([
            grip.topAnchor.constraint(equalTo: sheet.topAnchor),
            grip.leadingAnchor.constraint(equalTo: sheet.leadingAnchor),
            grip.trailingAnchor.constraint(equalTo: sheet.trailingAnchor),
            grip.heightAnchor.constraint(equalToConstant: 34),
            top.trailingAnchor.constraint(equalTo: sheet.trailingAnchor, constant: -10),
            top.centerYAnchor.constraint(equalTo: grip.centerYAnchor, constant: 2),
            plus.leadingAnchor.constraint(equalTo: sheet.leadingAnchor, constant: 10),
            plus.centerYAnchor.constraint(equalTo: top.centerYAnchor),
            bottom.leadingAnchor.constraint(equalTo: sheet.leadingAnchor, constant: 10),
            bottom.bottomAnchor.constraint(equalTo: sheet.bottomAnchor, constant: -7),
            handle.widthAnchor.constraint(equalToConstant: 25),
            handle.heightAnchor.constraint(equalToConstant: 25),
            handle.trailingAnchor.constraint(equalTo: sheet.trailingAnchor),
            handle.bottomAnchor.constraint(equalTo: sheet.bottomAnchor),
            progress.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            progress.trailingAnchor.constraint(equalTo: handle.leadingAnchor, constant: -5),
            scroll.topAnchor.constraint(equalTo: grip.bottomAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottom.topAnchor, constant: -3),
            scroll.leadingAnchor.constraint(equalTo: sheet.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: sheet.trailingAnchor)
        ])
        sheet.layoutSubtreeIfNeeded()
        editor.frame = NSRect(origin: .zero, size: scroll.contentSize)
        editor.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        scroll.documentView = editor
        editor.changed = { [weak self] text, done, count in
            guard let self else { return }
            let expanded = self.editor.completed.expanded
            let action = expanded ? "收起已完成事项" : "显示已完成事项"
            self.progress.title = count > 0 ? "\(done) / \(count)" : ""
            self.progress.isHidden = count == 0
            self.progress.isEnabled = done > 0
            self.progress.image = done > 0 ? NSImage(systemSymbolName: expanded ? "chevron.up" : "chevron.down",
                                                     accessibilityDescription: nil) : nil
            self.progress.toolTip = done > 0 ? action : nil
            self.progress.setAccessibilityLabel("已完成 \(done) 项，共 \(count) 项" + (done > 0 ? "，\(action)" : ""))
            if self.note.markdown != text {
                self.note.markdown = text
                self.window?.title = self.note.name
                self.onEdit?()
            }
        }
        editor.configure(note)
        for event in [NSNotification.Name.NSUndoManagerDidUndoChange, NSNotification.Name.NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(historyChanged),
                                                   name: event, object: history)
        }
        w.initialFirstResponder = editor
        w.delegate = self
        updatePaper()
        updatePinButton()
        updateChrome()
        recordFrame()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func button(_ symbol: String, _ label: String, _ action: Selector) -> NSButton {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage()
        let b = NSButton(image: image, target: self, action: action)
        b.toolTip = label
        b.isBordered = false
        b.bezelStyle = .regularSquare
        b.imagePosition = .imageOnly
        b.translatesAutoresizingMaskIntoConstraints = false
        b.widthAnchor.constraint(equalToConstant: 29).isActive = true
        b.heightAnchor.constraint(equalToConstant: 27).isActive = true
        buttons.append(b)
        return b
    }

    func keepOnScreen() {
        guard let w = window, let main = NSScreen.main else { return }
        let screen = NSScreen.screens.first { $0.visibleFrame.contains(NSPoint(x: w.frame.midX, y: w.frame.midY)) } ?? main
        let visible = screen.visibleFrame
        var f = w.frame
        f.size.width = min(f.width, visible.width)
        f.size.height = min(f.height, visible.height)
        f.origin.x = max(visible.minX, min(f.minX, visible.maxX - f.width))
        f.origin.y = max(visible.minY, min(f.minY, visible.maxY - f.height))
        if f != w.frame { w.setFrame(f, display: true) }
    }

    @objc private func historyChanged() { editor.style() }

    private func updateChrome() {
        let show = hovering || window?.isKeyWindow == true
        for b in buttons { b.alphaValue = show || (b === pinButton && note.pinned) ? 1 : 0 }
        handle.alphaValue = show ? 1 : 0
    }

    private func updatePaper() {
        let paper = Paper.at(note.color)
        sheet.paper = paper
        sheet.needsDisplay = true
        editor.paper = paper
        editor.style()
        for b in buttons { b.contentTintColor = paper.secondary }
        progress.contentTintColor = paper.accent
        grip.tint = paper.ink
        handle.tint = paper.ink
        grip.needsDisplay = true
        handle.needsDisplay = true
        pinButton.contentTintColor = note.pinned ? paper.accent : paper.secondary
    }

    private func updatePinButton() {
        pinButton.toolTip = note.pinned ? "切换为贴在桌面" : "切换为始终置顶"
        pinButton.image = NSImage(systemSymbolName: note.pinned ? "pin.fill" : "pin", accessibilityDescription: "置顶")
        pinButton.contentTintColor = note.pinned ? editor.paper.accent : editor.paper.secondary
    }

    func show(edit: Bool) {
        guard let w = window as? NoteWindow else { return }
        note.hidden = false
        if edit {
            NSApp.activate(ignoringOtherApps: true)
            w.raiseForEditing()
            w.makeKeyAndOrderFront(nil)
            w.makeFirstResponder(editor)
        } else { w.orderFront(nil) }
        onEdit?()
    }

    @objc func hideNote() {
        note.hidden = true
        window?.orderOut(nil)
        onEdit?()
    }
    @objc private func heading() { editor.format("# ") }
    @objc private func bullet() { editor.format("- ") }
    @objc private func task() { editor.format("- [ ] ") }
    @objc private func toggleCompleted() { editor.toggleCompleted() }
    @objc private func newNote() { onNew?() }
    @objc private func archiveNote() { onArchive?() }
    @objc private func exportNote() { MarkdownFile.export(note) }
    @objc private func toggleWidget() { onWidget?() }
    @objc private func remove() { onDelete?() }
    @objc func pin() { setPinned(!note.pinned) }

    @objc private func desktopMode() { setPinned(false) }
    @objc private func floatingMode() { setPinned(true) }

    private func setPinned(_ pinned: Bool) {
        note.pinned = pinned
        (window as? NoteWindow)?.applyPlacement(pinned: pinned, scope: desktopScope)
        updatePinButton()
        updateChrome()
        onEdit?()
    }

    @objc private func colors(_ sender: NSButton) {
        let menu = NSMenu()
        for (i, color) in Paper.all.enumerated() {
            let item = menu.addItem(withTitle: color.name, action: #selector(pick(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.state = note.color == i ? .on : .off
            item.image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
                color.accent.setFill()
                NSBezierPath(ovalIn: rect.insetBy(dx: 2, dy: 2)).fill()
                return true
            }
        }
        menu.popUp(positioning: nil, at: .init(x: 0, y: sender.bounds.height + 3), in: sender)
    }

    @objc private func pick(_ item: NSMenuItem) {
        note.color = item.tag
        updatePaper()
        onEdit?()
    }

    @objc private func more(_ sender: NSButton) {
        let menu = NSMenu()
        let desktop = menu.addItem(withTitle: "贴在桌面", action: #selector(desktopMode), keyEquivalent: "")
        desktop.target = self
        desktop.state = note.pinned ? .off : .on
        let floating = menu.addItem(withTitle: "始终置顶", action: #selector(floatingMode), keyEquivalent: "")
        floating.target = self
        floating.state = note.pinned ? .on : .off
        menu.addItem(.separator())
        let widget = menu.addItem(withTitle: "显示在小组件", action: #selector(toggleWidget), keyEquivalent: "")
        widget.target = self
        widget.state = note.widget == true ? .on : .off
        menu.addItem(withTitle: "导出 Markdown…", action: #selector(exportNote), keyEquivalent: "").target = self
        menu.addItem(withTitle: "归档便签", action: #selector(archiveNote), keyEquivalent: "").target = self
        menu.addItem(withTitle: "隐藏此便签", action: #selector(hideNote), keyEquivalent: "w").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: DeleteConfirmation().enabled ? "删除便签…" : "删除便签", action: #selector(remove), keyEquivalent: "").target = self
        menu.popUp(positioning: nil, at: .init(x: 0, y: sender.bounds.height), in: sender)
    }

    private func recordFrame() {
        guard let w = window else { return }
        note.frame = NSStringFromRect(w.frame)
        onEdit?()
    }
    func windowDidResize(_ notification: Notification) {
        editor.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        editor.needsDisplay = true
        recordFrame()
    }
    func windowDidMove(_ notification: Notification) { recordFrame() }
    func windowDidBecomeKey(_ notification: Notification) { updateChrome() }
    func windowDidResignKey(_ notification: Notification) {
        editor.tools.bar?.isHidden = true
        if let w = window, !note.pinned, w.level == .normal { w.level = NoteWindow.desktopLevel }
        updateChrome()
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { hideNote(); return false }
}
