import AppKit
import ServiceManagement
setbuf(stdout,nil)

var checks = 0
func check(_ ok: Bool, _ text: String) {
    guard ok else { fatalError(text) }
    checks += 1
    print("✓ \(text)")
}

let text: NSString = "# 清单🖋\r\n- [X] 写作\n[] 购物\n1. 读书\n> 摘记\n---\n"
let lines = Markdown.lines(text)
check(lines.count == 6, "CRLF 与结尾换行")
check(lines[0].block.kind == .heading(1), "标题")
check(lines[1].block.kind == .task(true), "大写 X")
check(text.substring(with: lines[2].body) == "购物", "含表情的 UTF-16 范围")
check(lines[3].block.next == "2. ", "数字续行")
check(lines[4].block.kind == .quote && lines[5].block.kind == .divider, "引用与分隔线")
check(Markdown.enter(text, selection: NSRange(location: lines[1].start, length: 0))?.text == "\n- [ ] ", "已完成项后新增未完成项")
check(Markdown.enter("- [ ] ", selection: NSRange(location: 6, length: 0))?.text == "", "空待办退出")
check(Markdown.block("012345678901234567890. oversized").kind == .text, "过长数字")
check(Markdown.line("a\n", at: 2).range.length == 0, "末行为空")
check(Markdown.line("", at: 0).range.length == 0, "空白便签")
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let db = Notebook(directory: dir)
defer { try? FileManager.default.removeItem(at: dir) }
let a = Note("# 记录\n[] 任务", color: 3)
let b = Note("第二张")
b.frame = "{{1, 2}, {350, 310}}"
b.pinned = true
b.hidden = true
try db.write([a, b])
a.markdown += "\n新内容"
try db.write([a, b])
let stored = try db.read()!
check(stored.count == 2 && stored[0].markdown == a.markdown && stored[0].name == "记录", "多便签与正文恢复")
check(stored[1].frame == b.frame && stored[1].pinned && stored[1].hidden && stored[0].color == 3, "窗口属性恢复")
let previous = try JSONDecoder().decode([Note].self, from: Data(contentsOf: db.backup))
check(previous[0].markdown == "# 记录\n[] 任务", "上一版备份")
try Data("bad".utf8).write(to: db.file)
do { _ = try db.read(); fatalError("损坏的文件应当报错") } catch { check(true, "损坏文件拒绝加载") }

let legacy = try JSONDecoder().decode([Note].self, from: Data(contentsOf: db.backup))
check(legacy.first?.archived == nil && legacy.first?.widget == nil, "旧版数据兼容")
let sampleNote = Note("# 项目\n- [ ] 任务🌱\n- [x] 测试\nSwiftUI", color: 1)
check(sampleNote.matches("swiftui", archived: false), "搜索正文忽略大小写")
let previewDir = dir.appendingPathComponent("Widget")
check(try WidgetPreview.publish(sampleNote, to: previewDir), "发布指定便签的预览")
let preview = WidgetPreview.read(previewDir)!
check(preview.title == "项目" && preview.completed == 1 && preview.total == 2, "小组件标题和待办汇总")
check(try !WidgetPreview.publish(sampleNote, to: previewDir), "内容相同不请求重复刷新")
let link = preview.link(for: preview.rows[0])
check(preview.taskLine(link, note: sampleNote)?.block.kind == .task(false), "待办链接映射")
check(preview.taskLine(preview.link(), note: sampleNote) == nil, "点击标题不改变勾选")
sampleNote.markdown = "# 项目\n- [ ] 新的任务\n- [x] 测试\nSwiftUI"
check(preview.taskLine(link, note: sampleNote) == nil, "重排后旧链接不会误改待办")
try WidgetPreview.publish(sampleNote, to: previewDir)
check(WidgetPreview.read(previewDir)?.revision != preview.revision, "更新预览版本")
sampleNote.widget = true
sampleNote.setArchived(true)
check(sampleNote.hidden && sampleNote.widget == nil && sampleNote.matches("项目", archived: true), "归档自动停止展示")
try WidgetPreview.publish(nil, to: previewDir)
check(WidgetPreview.read(previewDir) == nil, "停止显示清理预览")
sampleNote.setArchived(false)
check(!sampleNote.hidden && sampleNote.matches("", archived: false), "归档恢复")
let md = dir.appendingPathComponent("笔记.md")
try MarkdownFile.write(sampleNote, to: md)
check(try MarkdownFile.load(md).markdown == sampleNote.markdown, "Markdown 导入导出往返")
let multiline: NSString = "a\r\nb🌱\r\nc\r\n"
let drop = Markdown.move(multiline, from: 0, before: 3)!
check(multiline.replacingCharacters(in: drop.range, with: drop.text) == "b🌱\r\nc\r\na\r\n", "段落下移保留换行和表情")
let up = Markdown.move(multiline, from: 2, before: 0)!
check(multiline.replacingCharacters(in: up.range, with: up.text) == "c\r\na\r\nb🌱\r\n", "段落上移")
check(Markdown.move(multiline, from: 1, before: 2) == nil, "拖回原位不改动")
check(Markdown.wrap("中文", range: NSRange(location: 0, length: 2), marker: "**")?.text == "**中文**", "浮动栏添加加粗")
check(Markdown.wrap("**中文**", range: NSRange(location: 2, length: 2), marker: "**")?.text == "中文", "再次使用取消格式")

if CommandLine.arguments.contains("--ui") {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    let suite = "DeskNote.Tests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    final class TestLogin: LoginService {
        var status: SMAppService.Status = .notRegistered
        var requests = 0
        func register() throws { requests += 1; status = .enabled }
        func unregister() throws { status = .notRegistered }
    }
    let login = TestLogin()
    let hotkey = QuickNote()
    let settings = LaunchSettings(quick: hotkey, defaults: defaults, service: login)
    let visible = Note("上次可见")
    let hidden = Note("已隐藏")
    hidden.hidden = true
    let archived = Note("归档")
    archived.archived = true
    check(settings.restoreNotes && settings.shouldRestore(visible), "恢复默认开启")
    check(!settings.shouldRestore(hidden) && !settings.shouldRestore(archived), "不恢复已隐藏或已归档的便签")
    check(settings.shortcutRequested, "首次默认启用全局快捷键")
    defaults.set(true, forKey: "disableQuickNote")
    check(!settings.shortcutRequested, "保留旧版快捷键偏好")
    try settings.enableLoginByDefault()
    check(login.status == .enabled && login.requests == 1, "首次默认注册登录项")
    let menu = NSMenu()
    settings.appendItems(to: menu)
    check(menu.items.map(\.title) == ["登录时自动启动", "启动时恢复桌面便签", "启用全局快捷键  ⌥⌘N"], "三个菜单栏设置")
    check(menu.items.map(\.state) == [.on, .on, .off], "菜单反映实际状态")
    menu.performActionForItem(at: 0)
    menu.performActionForItem(at: 1)
    let next = LaunchSettings(quick: hotkey, defaults: defaults, service: login)
    try next.enableLoginByDefault()
    check(login.status == .notRegistered && login.requests == 1, "用户关闭登录项后不会自动重开")
    check(!next.shouldRestore(visible) && !visible.hidden, "启动不展示时保留上次窗口状态")
    menu.performActionForItem(at: 0)
    menu.performActionForItem(at: 1)
    check(login.status == .enabled && next.shouldRestore(visible), "重新开启自启与恢复")
    login.status = .notRegistered
    try next.enableLoginByDefault()
    check(login.status == .notRegistered, "尊重系统设置中的禁用选择")
    defaults.removeObject(forKey: "loginItemInitialized")
    login.status = .requiresApproval
    try next.enableLoginByDefault()
    let pendingMenu = NSMenu()
    next.appendItems(to: pendingMenu)
    check(pendingMenu.items.first?.state == .mixed && login.requests == 2, "待批准时显示真实状态和系统入口")
    let pref = DeleteConfirmation(defaults: defaults)
    check(pref.enabled, "默认询问删除")
    let cancel = pref.allowsDeletion(of: "测试") { alert in
        check(alert.showsSuppressionButton && alert.suppressionButton?.state == .off, "删除框包含默认未选中的选项")
        alert.suppressionButton?.state = .on
        return .alertFirstButtonReturn
    }
    check(!cancel && pref.enabled, "勾选后取消不会关闭确认")
    let once = pref.allowsDeletion(of: "测试") { _ in .alertSecondButtonReturn }
    check(once && pref.enabled, "普通删除保留二次确认")
    let accept = pref.allowsDeletion(of: "测试") { alert in
        alert.suppressionButton?.state = .on
        return .alertSecondButtonReturn
    }
    let saved = DeleteConfirmation(defaults: UserDefaults(suiteName: suite)!)
    check(accept && !saved.enabled, "选择不再询问并确认后持久化")
    check(saved.allowsDeletion(of: "另一张") { _ in fatalError("不应弹框") }, "对后续便签跳过弹框")
    saved.enabled.toggle()
    check(pref.enabled && !pref.allowsDeletion(of: "测试") { _ in .alertFirstButtonReturn }, "重新打开删除前确认")
    let sample = Note("# 今日随记\n点这里，就可以开始写了。\n- [x] 试着勾选一项待办\n- [ ] 拖动顶部，把便签放到桌角\n- [ ] 用 ⌘N 新建一张便签\n\n> 行首输入 [] 加空格，创建待办。")
    let c = NoteController(note: sample, origin: NSPoint(x: 200, y: 200))
    let w = c.window!
    let editor = c.editor
    check(!sample.pinned && w.level == NoteWindow.desktopLevel && w.level.rawValue < NSWindow.Level.normal.rawValue, "新便签默认贴在桌面")
    let desktopBehavior = w.collectionBehavior
    check(settings.desktopScope == .current && desktopBehavior == [.managed, .ignoresCycle],
          "升级和首次启动默认仅在当前桌面显示")
    check(w.animationBehavior == .none && !w.hidesOnDeactivate, "禁止自动出入动画和失活隐藏")
    let focus = Notification(name: NSWindow.didBecomeKeyNotification, object: w)
    let blur = Notification(name: NSWindow.didResignKeyNotification, object: w)
    c.show(edit: false)
    let windowNumber = w.windowNumber
    let savedFrame = w.frame
    let desktopMenu = NSMenu()
    settings.appendDesktopItems(to: desktopMenu)
    check(desktopMenu.items.map(\.title) == ["仅在当前桌面显示", "在所有桌面显示"] &&
          desktopMenu.items.map(\.state) == [.on, .off], "两项桌面范围默认只勾选第一项")
    let hiddenWindow = NoteController(note: hidden, origin: .zero)
    var changes = 0
    settings.onDesktopScopeChange = { scope in
        changes += 1
        c.desktopScope = scope
        hiddenWindow.desktopScope = scope
    }
    let allBehavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle,
                                                     .canJoinAllApplications, .fullScreenAuxiliary]
    desktopMenu.performActionForItem(at: 1)
    desktopMenu.performActionForItem(at: 1)
    check(changes == 1 && w.collectionBehavior == allBehavior && desktopMenu.items.map(\.state) == [.off, .on],
          "所有桌面即时生效，重复选中不重复应用")
    check(hidden.hidden && !hiddenWindow.window!.isVisible && hiddenWindow.window!.collectionBehavior == allBehavior,
          "隐藏便签更新范围但不会弹出")
    let restoredSettings = LaunchSettings(quick: hotkey, defaults: defaults, service: login)
    let restoredMenu = NSMenu()
    restoredSettings.appendDesktopItems(to: restoredMenu)
    let restoredWindow = NoteController(note: Note(), origin: .zero, desktopScope: restoredSettings.desktopScope)
    check(restoredMenu.items.map(\.state) == [.off, .on] && restoredWindow.window!.collectionBehavior == allBehavior,
          "重新启动后菜单与新窗口沿用保存的范围")
    desktopMenu.performActionForItem(at: 0)
    check(restoredSettings.desktopScope == .current && w.collectionBehavior == desktopBehavior &&
          w.isVisible && w.windowNumber == windowNumber && w.frame == savedFrame && w.isOnActiveSpace,
          "回到当前桌面不换窗、不移位")
    for _ in 0..<20 {
        c.windowDidBecomeKey(focus)
        precondition(w.level == NoteWindow.desktopLevel, "被动回焦时不应抬升到普通层")
        c.windowDidResignKey(blur)
        precondition(w.level == NoteWindow.desktopLevel && w.collectionBehavior == desktopBehavior)
    }
    check(w.isVisible && w.windowNumber == windowNumber && w.frame == savedFrame, "反复被动回焦不切层、不换窗、不移动")
    c.show(edit: true)
    check(w.level == .normal, "主动打开仍可以临时到前台")
    desktopMenu.performActionForItem(at: 1)
    desktopMenu.performActionForItem(at: 0)
    check(w.level == .normal && w.collectionBehavior == desktopBehavior, "切换范围时保留编辑层级")
    c.windowDidResignKey(blur)
    check(w.level == NoteWindow.desktopLevel, "编辑结束后回到桌面层")
    c.show(edit: true)
    func waitForLayout() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.14))
        w.contentView?.layoutSubtreeIfNeeded()
        w.displayIfNeeded()
    }
    func capture(_ name: String) throws {
        let v = w.contentView!
        let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
        v.cacheDisplay(in: v.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/" + name + ".png"))
    }
    waitForLayout()
    try capture("window")
    check(w.firstResponder === editor, "窗口直接编辑")
    check(editor.textLayoutManager != nil, "TextKit 2")
    check(editor.markerRect(editor.rows[2]) == nil && sample.markdown.contains("[x]"), "已完成事项重开时收起并保留原文")
    let rect = editor.markerRect(editor.rows[3])!
    check(rect.midY > 40 && rect.midY < 120, "复选框命中坐标")
    let p = editor.convert(NSPoint(x: rect.midX, y: rect.midY), to: nil)
    let click = NSEvent.mouseEvent(with: .leftMouseDown, location: p, modifierFlags: [], timestamp: 0,
        windowNumber: w.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    c.windowDidResignKey(blur)
    w.sendEvent(click)
    check(w.level == .normal, "直接点击桌面便签仍抬高层级")
    check(editor.rows[3].block.kind == .task(true), "鼠标切换任务")
    waitForLayout()
    editor.undoManager?.undo()
    check(editor.rows[3].block.kind == .task(false), "撤销勾选")
    let progress = w.contentView!.subviews.compactMap { $0 as? NSButton }.first { $0.toolTip == "显示已完成事项" }!
    progress.performClick(nil)
    check(editor.completed.expanded && editor.markerRect(editor.rows[2]) != nil, "点击进度展开已完成事项")
    editor.toggleTask(editor.rows[2])
    check(editor.completed.hidden.isEmpty && !editor.completed.expanded && !sample.markdown.contains("[x]"),
          "取消勾选后恢复到待办列表")
    let fadeSample = Note("- [ ] 同名\n- [ ] 同名\n- [ ] 取消\n- [ ] 保留")
    let fading = NoteController(note: fadeSample, origin: .zero)
    fading.show(edit: false)
    let list = fading.editor
    let originalY = list.markerRect(list.rows[3])!.minY
    list.toggleTask(list.rows[0])
    list.toggleTask(list.rows[2])
    list.toggleTask(list.rows[2])
    RunLoop.main.run(until: Date().addingTimeInterval(1.1))
    list.toggleTask(list.rows[1])
    list.insertText("🌿\n", replacementRange: NSRange(location: 0, length: 0))
    let fullMarkdown = fadeSample.markdown
    RunLoop.main.run(until: Date().addingTimeInterval(1.6))
    check(list.completed.hidden.isEmpty && list.markerRect(list.rows[1]) != nil, "3 秒内保留已勾选行")
    RunLoop.main.run(until: Date().addingTimeInterval(0.65))
    check(list.subviews.contains { $0.alphaValue > 0.1 && $0.alphaValue < 0.9 }, "3 秒后整行渐隐")
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    check(list.completed.hidden == [list.rows[1].range.location], "同名待办各自计时，插入新行不影响原计时")
    RunLoop.main.run(until: Date().addingTimeInterval(1.15))
    check(list.completed.hidden == [list.rows[1].range.location, list.rows[2].range.location] &&
          list.markerRect(list.rows[3]) != nil && list.markerRect(list.rows[4])!.minY < originalY,
          "取消勾选后不会被隐藏，收起后自动补位")
    check(fadeSample.markdown == fullMarkdown && list.string == fullMarkdown, "淡出不改写正文")
    check(!list.shouldChangeText(in: NSRange(location: 0, length: list.string.utf16.count), replacementString: "") &&
          list.completed.expanded && list.string == fullMarkdown, "跨过隐藏行的删除先展开确认，避免误删")
    list.toggleCompleted()
    list.toggleTask(list.rows[1])
    check(!list.completed.hidden.contains(list.rows[1].range.location) && list.rows[1].block.kind == .task(false),
          "小组件取消勾选能恢复隐藏的事项")
    fading.window?.orderOut(nil)

    // Exercise the actual text pixels, even when TextKit lays out every paragraph.
    let wrapped = Note("保留这一行\n- [ ] 写完 **长文** 和 `code` 🌿，这条待办会自动换行，末尾还有一些文字")
    let preview = NoteController(note: wrapped, origin: .zero)
    preview.show(edit: false)
    let body = preview.editor
    body.textContentStorage?.delegate = nil
    body.setSelectedRange(NSRange(location: 0, length: 0))
    let box = body.markerRect(body.rows[1])!
    let point = body.convert(NSPoint(x: box.midX, y: box.midY), to: nil)
    body.mouseDown(with: NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
        timestamp: 0, windowNumber: preview.window!.windowNumber, context: nil, eventNumber: 2,
        clickCount: 1, pressure: 1)!)
    func bodyContrast() -> CGFloat {
        let view = preview.window!.contentView!
        view.layoutSubtreeIfNeeded()
        preview.window!.displayIfNeeded()
        // Skip the checkbox and measure the text against the blank left margin.
        let area = view.convert(NSRect(x: 39, y: box.minY - 2, width: 285, height: 70), from: body)
        let image = view.bitmapImageRepForCachingDisplay(in: area)!
        view.cacheDisplay(in: area, to: image)
        let background = image.colorAt(x: 0, y: 0)!.brightnessComponent
        var contrast: CGFloat = 0
        for y in stride(from: 0, to: image.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: image.pixelsWide, by: 2) {
                contrast += abs(image.colorAt(x: x, y: y)!.brightnessComponent - background)
            }
        }
        return contrast
    }
    let beforeFade = bodyContrast()
    check(beforeFade > 10 && wrapped.markdown.contains("[x]"), "点击末项后保留换行正文")
    RunLoop.main.run(until: Date().addingTimeInterval(3.35))
    let duringFade = bodyContrast()
    check(duringFade > 0 && duringFade < beforeFade * 0.95, "正文自身的可见像素逐渐变淡")
    RunLoop.main.run(until: Date().addingTimeInterval(0.65))
    check(bodyContrast() < 1, "即使系统仍排版已完成段落，正文、表情和行内样式也完全消失")
    body.toggleCompleted()
    check(bodyContrast() > 10, "展开后完整显示已完成正文")
    preview.window?.orderOut(nil)

    let finished = NoteController(note: Note("- [x] 完成"), origin: .zero)
    let empty = finished.editor
    empty.insertText("新", replacementRange: empty.selectedRange())
    empty.insertText("内容", replacementRange: empty.selectedRange())
    check(empty.string == "- [x] 完成\n新内容", "全部完成后继续输入不会覆盖已完成事项")
    editor.selectAll(nil)
    editor.insertText("[] 你好🌿", replacementRange: editor.selectedRange())
    editor.insertNewline(nil)
    check(sample.markdown == "[] 你好🌿\n- [ ] ", "中文与表情续行")
    editor.insertNewline(nil)
    check(sample.markdown == "[] 你好🌿\n", "回车退出列表")
    editor.format("# ")
    editor.insertText("小标题", replacementRange: editor.selectedRange())
    check(sample.markdown.hasSuffix("# 小标题"), "工具栏切换标题")
    editor.insertNewline(nil)
    editor.insertText("**写作** 和 ~~完成~~，\u{60}code\u{60}", replacementRange: editor.selectedRange())
    waitForLayout()
    try capture("formatted")
    editor.selectAll(nil)
    editor.insertText("第一行\n第二行\n第三行", replacementRange: editor.selectedRange())
    waitForLayout()
    editor.setSelectedRange(NSRange(location: 0, length: 3))
    editor.formatInline("~~")
    check(sample.markdown.hasPrefix("~~第一行~~"), "选区格式写回模型")
    editor.formatInline("~~")
    check(sample.markdown.hasPrefix("第一行"), "格式可切换")
    let box1 = editor.markerRect(editor.rows[0])!
    let box3 = editor.markerRect(editor.rows[2])!
    func rowEvent(_ type: NSEvent.EventType, y: CGFloat) -> NSEvent {
        let p = editor.convert(NSPoint(x: 9, y: y), to: nil)
        return NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: 0,
            windowNumber: w.windowNumber, context: nil, eventNumber: 3, clickCount: 1, pressure: 1)!
    }
    editor.mouseDown(with: rowEvent(.leftMouseDown, y: box1.midY))
    editor.mouseDragged(with: rowEvent(.leftMouseDragged, y: box3.midY + 3))
    editor.mouseUp(with: rowEvent(.leftMouseUp, y: box3.midY + 3))
    check(sample.markdown == "第二行\n第三行\n第一行", "拖动句柄重排正文")
    var commandCount = 0
    editor.tools.presentCommands = { menu, _ in
        commandCount = menu.items.count
        menu.performActionForItem(at: 0)
    }
    editor.selectAll(nil)
    editor.insertText("", replacementRange: editor.selectedRange())
    editor.insertText("/", replacementRange: editor.selectedRange())
    waitForLayout()
    check(commandCount == 7, "行首斜杠提供七项命令")
    check(sample.markdown == "- [ ] ", "选择待办后替换斜杠")
    commandCount = 0
    editor.insertText("A/B", replacementRange: editor.selectedRange())
    editor.insertText("/", replacementRange: editor.selectedRange())
    waitForLayout()
    check(commandCount == 0 && sample.markdown.hasSuffix("A/B/"), "正文中的斜杠不弹窗")
    c.pin()
    check(w.level == .floating, "置顶")
    c.windowDidBecomeKey(focus)
    c.windowDidResignKey(blur)
    check(w.level == .floating && w.collectionBehavior == desktopBehavior, "置顶也遵守仅当前桌面")
    desktopMenu.performActionForItem(at: 1)
    check(w.level == .floating && w.collectionBehavior == [.canJoinAllSpaces, .stationary, .ignoresCycle],
          "所有桌面下置顶保持原有空间策略")
    desktopMenu.performActionForItem(at: 0)
    w.setFrame(NSRect(x: 220, y: 240, width: 312, height: 222), display: true)
    waitForLayout()
    check(NSRectFromString(sample.frame) == w.frame, "重设尺寸和位置")
    func drag(_ location: NSPoint, dx: CGFloat, dy: CGFloat) {
        let view = w.contentView!.hitTest(location)!
        func mouse(_ type: NSEvent.EventType, at p: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: 0,
                windowNumber: w.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 1)!
        }
        view.mouseDown(with: mouse(.leftMouseDown, at: location))
        view.mouseDragged(with: mouse(.leftMouseDragged, at: NSPoint(x: location.x + dx, y: location.y + dy)))
        view.mouseUp(with: mouse(.leftMouseUp, at: location))
        waitForLayout()
    }
    let old = w.frame
    drag(NSPoint(x: old.width / 2, y: old.height - 16), dx: 30, dy: -25)
    check(w.frame.minX == old.minX + 30 && w.frame.minY == old.minY - 25, "顶部拖动")
    drag(NSPoint(x: old.width - 13, y: 12), dx: 40, dy: -35)
    check(w.frame.width == old.width + 40 && w.frame.height == old.height + 35, "右下角拖动缩放")
    try db.write([sample])
    let reopened = NoteController(note: try db.read()!.first!, origin: .zero)
    check(reopened.window!.frame == w.frame && reopened.editor.string == editor.string, "从磁盘重新创建窗口")
    check(reopened.window!.level == .floating, "置顶模式重新载入")
    c.pin()
    check(!sample.pinned && w.level == NoteWindow.desktopLevel, "取消置顶回桌面")
    check(w.collectionBehavior == desktopBehavior, "取消置顶后仍只属于当前桌面")
    try db.write([sample])
    let desk = NoteController(note: try db.read()!.first!, origin: .zero)
    check(desk.window!.level == NoteWindow.desktopLevel, "贴在桌面模式重新载入")
    c.hideNote()
    check(!w.isVisible && sample.hidden, "隐藏")
    c.show(edit: true)
    check(w.isVisible && !sample.hidden, "重新显示")
    w.orderOut(nil)
}
print("通过 \(checks) 项检查")
