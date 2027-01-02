import AppKit
import WidgetKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let notebook = Notebook(directory: FileManager.default.urls(for: .applicationSupportDirectory,
        in: .userDomainMask)[0].appendingPathComponent("DeskNote", isDirectory: true))
    private let confirmation = DeleteConfirmation()
    private var controllers: [NoteController] = []
    private let library = LibraryState()
    private var libraryWindow: NSWindow?
    private let quick = QuickNote()
    private lazy var settings = LaunchSettings(quick: quick)
    private var activeNotes: [NoteController] { controllers.filter { $0.note.archived != true } }
    private var widgetDirectory: URL { notebook.directory.appendingPathComponent("Widget", isDirectory: true) }
    private var widgetCount: Int?
    private var ready = false
    private var pendingURLs: [URL] = []
    private var status: NSStatusItem?
    private var timer: Timer?
    private var unsaved = false
    private var failed = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildMainMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let button = status?.button
        button?.image = NSImage(systemSymbolName: "note.text", accessibilityDescription: "DeskNote 便签")
        button?.toolTip = "DeskNote 便签"
        let menu = NSMenu()
        menu.delegate = self
        status?.menu = menu
        settings.onDesktopScopeChange = { [weak self] scope in
            self?.controllers.forEach { $0.desktopScope = scope }
        }
        do {
            if let notes = try notebook.read() {
                for note in notes { add(note, focus: false, restoring: true) }
                if notes.isEmpty && settings.restoreNotes && pendingURLs.isEmpty { add(Note(), focus: false) }
            } else {
                add(Note("""
                # 今日随记
                点这里，就可以开始写了。
                - [x] 试着勾选一项待办
                - [ ] 拖动顶部，把便签放到桌角
                - [ ] 用 ⌘N 新建一张便签

                > 行首输入 [] 加空格，创建待办。
                """), focus: false, restoring: true)
            }
            quick.action = { [weak self] in self?.newNote() }
            settings.start()
            ready = true
            WidgetCenter.shared.reloadAllTimelines()
            queryWidgets()
            let pending = pendingURLs
            pendingURLs = []
            for url in pending { openWidget(url) }
            scheduleSave()
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "无法载入便签，原文件已保留"
            alert.informativeText = "请检查 \(notebook.file.path) 和同目录的 notes.previous.json。\n\(error.localizedDescription)"
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    private func buildMainMenu() {
        let main = NSMenu()
        let appMenu = NSMenu(title: "DeskNote")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "新建便签", action: #selector(newNote), keyEquivalent: "n").target = self
        appMenu.addItem(withTitle: "隐藏当前便签", action: #selector(hideCurrent), keyEquivalent: "w").target = self
        appMenu.addItem(withTitle: "搜索与归档…", action: #selector(showLibrary), keyEquivalent: "f").target = self
        appMenu.addItem(withTitle: "导入 Markdown…", action: #selector(importNotes), keyEquivalent: "o").target = self
        appMenu.addItem(withTitle: "退出 DeskNote", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "编辑")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        for (title, action, key) in [("撤销", "undo:", "z"), ("重做", "redo:", "Z"), ("剪切", "cut:", "x"),
                                     ("拷贝", "copy:", "c"), ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        NSApp.mainMenu = main
    }

    private func add(_ note: Note, focus: Bool, restoring: Bool = false) {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let offset = CGFloat(controllers.count % 8) * 27
        var origin = NSPoint(x: visible.maxX - 408 - offset, y: visible.maxY - 363 - offset)
        // Prefer an empty area when possible. Cascade once all slots are occupied.
        if note.frame.isEmpty {
            let windows = controllers.compactMap { $0.note.hidden ? nil : $0.window?.frame }
            slots: for x in stride(from: visible.maxX - 408, through: visible.minX, by: -374) {
                for y in stride(from: visible.maxY - 363, through: visible.minY, by: -330) {
                    let slot = NSRect(x: x, y: y, width: 354, height: 310)
                    if !windows.contains(where: { $0.intersects(slot.insetBy(dx: -8, dy: -8)) }) {
                        origin = slot.origin
                        break slots
                    }
                }
            }
        }
        let c = NoteController(note: note, origin: origin, desktopScope: settings.desktopScope)
        controllers.append(c)
        c.onEdit = { [weak self] in self?.scheduleSave() }
        c.onNew = { [weak self] in self?.newNote() }
        c.onWidget = { [weak self, weak c] in
            guard let self, let c else { return }
            self.selectWidget(c.note.widget == true ? nil : c)
        }
        c.onArchive = { [weak self, weak c] in
            if let c { self?.toggleArchive(c) }
        }
        c.onDelete = { [weak self, weak c] in
            guard let self, let c else { return }
            guard self.confirmation.allowsDeletion(of: c.note.name) else { return }
            c.window?.orderOut(nil)
            self.controllers.removeAll { $0 === c }
            self.scheduleSave()
            self.save()
        }
        if !restoring || settings.shouldRestore(note) { c.show(edit: focus) }
    }

    private func toggleArchive(_ controller: NoteController) {
        let archiving = controller.note.archived != true
        controller.note.setArchived(archiving)
        if archiving { controller.hideNote() } else { controller.show(edit: true) }
        scheduleSave()
        save()
    }

    private func find(_ id: UUID) -> NoteController? { controllers.first { $0.note.id == id } }

    @objc private func showLibrary() {
        library.notes = controllers.map(\.note)
        if libraryWindow == nil {
            let view = NoteLibrary(library: library, open: { [weak self] id in
                guard let self, let c = self.find(id) else { return }
                self.libraryWindow?.orderOut(nil)
                if c.note.archived == true { self.toggleArchive(c) } else { c.show(edit: true) }
            }, archive: { [weak self] id in
                if let c = self?.find(id) { self?.toggleArchive(c) }
            }, chooseWidget: { [weak self] id in self?.find(id)?.onWidget?() })
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "便签库"
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 525, height: 406))
            window.center()
            libraryWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        libraryWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func importNotes() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "导入 Markdown"
        panel.allowedContentTypes = MarkdownFile.types
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        do {
            let notes = try panel.urls.map { try MarkdownFile.load($0) }
            for note in notes { add(note, focus: note === notes.last) }
            save()
        } catch { NSAlert(error: error).runModal() }
    }

    private func selectWidget(_ selected: NoteController?) {
        for c in controllers { c.note.widget = c === selected ? true : nil }
        scheduleSave()
        save()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if ready { for url in urls { openWidget(url) } }
        else { pendingURLs.append(contentsOf: urls) }
    }

    private func openWidget(_ url: URL) {
        guard url.scheme == "desknote" else { return }
        let selected = controllers.first { $0.note.widget == true && $0.note.archived != true }
        if url.absoluteString == "desknote://compose" {
            if let selected { selected.show(edit: true) }
            else { newNote(); selectWidget(controllers.last) }
            return
        }
        guard let c = selected, let preview = WidgetPreview.read(widgetDirectory),
              preview.id == c.note.id else { return }
        if url == preview.link() { c.show(edit: true) }
        else if let line = preview.taskLine(url, note: c.note), c.editor.string == c.note.markdown {
            c.editor.toggleTask(line)
            save()
        } else if url.host == "task" {
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetPreview.kind)
        }
    }

    @objc private func newNote() { add(Note(), focus: true) }
    @objc private func hideCurrent() {
        if libraryWindow?.isKeyWindow == true { libraryWindow?.orderOut(nil) }
        else { controllers.first { $0.window?.isKeyWindow == true }?.hideNote() }
    }
    @objc private func showAll() { for c in activeNotes { c.show(edit: false) } }
    @objc private func hideAll() { for c in controllers { c.hideNote() } }
    @objc private func choose(_ item: NSMenuItem) { (item.representedObject as? NoteController)?.show(edit: true) }
    @objc private func revealFolder() { NSWorkspace.shared.open(notebook.directory) }

    @objc private func toggleConfirmation() { confirmation.enabled.toggle() }

    private func queryWidgets() {
        WidgetCenter.shared.getCurrentConfigurations { [weak self] result in
            let count = (try? result.get())?.filter { $0.kind == WidgetPreview.kind }.count
            DispatchQueue.main.async { [weak self] in self?.widgetCount = count }
        }
    }

    @objc private func widgetSelection(_ item: NSMenuItem) {
        selectWidget(item.representedObject as? NoteController)
    }

    @objc private func refreshWidgets() {
        scheduleSave()
        save()
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetPreview.kind)
        queryWidgets()
    }

    private func widgetMenu() -> NSMenu {
        let sub = NSMenu()
        let state = widgetCount.map { $0 == 0 ? "尚未添加" : "已添加 " + String($0) + " 个" } ?? "尚未获取添加状态"
        sub.addItem(withTitle: state, action: nil, keyEquivalent: "")
        sub.addItem(withTitle: "右键桌面 → 编辑小组件 → 搜索 DeskNote", action: nil, keyEquivalent: "")
        sub.addItem(.separator())
        let empty = sub.addItem(withTitle: "点击新建便签", action: #selector(widgetSelection(_:)), keyEquivalent: "")
        empty.target = self
        empty.state = activeNotes.contains { $0.note.widget == true } ? .off : .on
        for c in activeNotes.reversed() {
            let item = sub.addItem(withTitle: c.note.name, action: #selector(widgetSelection(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = c
            item.state = c.note.widget == true ? .on : .off
        }
        sub.addItem(.separator())
        sub.addItem(withTitle: "刷新小组件", action: #selector(refreshWidgets), keyEquivalent: "").target = self
        return sub
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        queryWidgets()
        menu.removeAllItems()
        menu.addItem(withTitle: "新建便签", action: #selector(newNote), keyEquivalent: "n").target = self
        menu.addItem(withTitle: "搜索与归档…", action: #selector(showLibrary), keyEquivalent: "f").target = self
        menu.addItem(withTitle: "导入 Markdown…", action: #selector(importNotes), keyEquivalent: "o").target = self
        menu.addItem(withTitle: "桌面小组件", action: nil, keyEquivalent: "").submenu = widgetMenu()
        if !activeNotes.isEmpty {
            menu.addItem(.separator())
            for c in activeNotes.reversed() {
                let item = menu.addItem(withTitle: c.note.name, action: #selector(choose(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = c
                let icon = c.note.hidden ? "eye.slash" : (c.note.pinned ? "pin.fill" : "note.text")
                item.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
            }
            menu.addItem(.separator())
            menu.addItem(withTitle: "显示全部便签", action: #selector(showAll), keyEquivalent: "").target = self
            menu.addItem(withTitle: "隐藏全部便签", action: #selector(hideAll), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        settings.appendDesktopItems(to: menu)
        menu.addItem(.separator())
        settings.appendItems(to: menu)
        menu.addItem(.separator())
        let confirm = menu.addItem(withTitle: "删除前确认", action: #selector(toggleConfirmation), keyEquivalent: "")
        confirm.target = self
        confirm.state = confirmation.enabled ? .on : .off
        if failed { menu.addItem(withTitle: "保存失败，点此重试", action: #selector(save), keyEquivalent: "").target = self }
        menu.addItem(withTitle: "打开数据文件夹", action: #selector(revealFolder), keyEquivalent: "").target = self
        menu.addItem(withTitle: "退出 DeskNote", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
    }

    private func scheduleSave() {
        if libraryWindow?.isVisible == true { library.notes = controllers.map(\.note) }
        unsaved = true
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in self?.save() }
        }
    }

    @objc private func save() {
        timer?.invalidate()
        timer = nil
        guard unsaved else { return }
        do {
            try notebook.write(controllers.map(\.note))
            let selected = controllers.first { $0.note.widget == true && $0.note.archived != true }?.note
            if try WidgetPreview.publish(selected, to: widgetDirectory) {
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetPreview.kind)
            }
            unsaved = false
            failed = false
            status?.button?.title = ""
        } catch {
            if !failed {
                failed = true
                status?.button?.title = "!"
                let alert = NSAlert(error: error)
                alert.messageText = "无法自动保存便签，请检查数据文件夹权限和可用空间。"
                alert.runModal()
            }
        }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) { controllers.forEach { $0.keepOnScreen() } }
    func applicationDidResignActive(_ notification: Notification) { save() }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        save()
        guard unsaved else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "仍有修改没有保存"
        alert.addButton(withTitle: "取消退出")
        alert.addButton(withTitle: "放弃修改并退出")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if activeNotes.isEmpty { showLibrary() }
        else if !flag { showAll() }
        else { controllers.last(where: { !$0.note.hidden })?.show(edit: true) }
        return false
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.run()
