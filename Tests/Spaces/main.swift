// Optional integration probe. Observe only our two blank fixture windows.
// The companion enters and exits its own full screen, without sending input.
import AppKit

let app = NSApplication.shared
let helper = CommandLine.arguments.contains("--companion")
app.setActivationPolicy(helper ? .regular : .accessory)
app.finishLaunching()
let events = NotificationCenter.default
if helper {
    let view = NSWindow(contentRect: .init(x: 0, y: 0, width: 760, height: 460),
                        styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    view.collectionBehavior = .fullScreenPrimary
    view.title = "DeskNote · 全屏切换测试"
    let label = NSTextField(labelWithString: "DeskNote 正在测试全屏切换，稍后自动返回桌面")
    label.textColor = .secondaryLabelColor
    label.font = .systemFont(ofSize: 18, weight: .medium)
    label.translatesAutoresizingMaskIntoConstraints = false
    let body = view.contentView!
    body.addSubview(label)
    NSLayoutConstraint.activate([label.centerXAnchor.constraint(equalTo: body.centerXAnchor),
                                 label.centerYAnchor.constraint(equalTo: body.centerYAnchor)])
    view.center()
    view.isReleasedWhenClosed = false
    var entered = false
    var finished = false
    let enter = events.addObserver(forName: NSWindow.didEnterFullScreenNotification, object: view, queue: .main) { _ in
        entered = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { view.toggleFullScreen(nil) }
    }
    let leave = events.addObserver(forName: NSWindow.didExitFullScreenNotification, object: view, queue: .main) { _ in
        finished = true
    }
    app.activate(ignoringOtherApps: true)
    view.makeKeyAndOrderFront(nil)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { view.toggleFullScreen(nil) }
    let timeout = Date().addingTimeInterval(7)
    while !finished && Date() < timeout {
        if let event = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.03), inMode: .default, dequeue: true) {
            app.sendEvent(event)
        }
        app.updateWindows()
    }
    view.orderOut(nil)
    events.removeObserver(enter)
    events.removeObserver(leave)
    print("Fullscreen entered=\(entered) returned=\(finished)")
    exit(entered && finished ? 0 : 1)
}

let screen = NSScreen.main!.visibleFrame
let all = NoteController(note: Note("# 对照\n在所有桌面显示"),
                         origin: .init(x: screen.midX - 365, y: screen.midY - 150), desktopScope: .all)
let current = NoteController(note: Note("# 对照\n仅在当前桌面显示"),
                             origin: .init(x: screen.midX + 10, y: screen.midY - 150))
all.show(edit: false)
current.show(edit: false)
defer { all.window?.orderOut(nil); current.window?.orderOut(nil) }
let start = Date()
var spaceChanges = 0
let workspace = NSWorkspace.shared.notificationCenter
let listener = workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
    spaceChanges += 1
}
defer { workspace.removeObserver(listener) }
let process = Process()
process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
process.arguments = ["--companion"]
var previous = ""
var inactive = [0, 0]
var samples = 0
let windows = [all.window!, current.window!]
let id = windows[1].windowNumber
var stable = true
func sample() {
    samples += 1
    let state = windows.enumerated().map { i, w -> String in
        let active = w.isOnActiveSpace
        if !active { inactive[i] += 1 }
        if i == 1 && (w.windowNumber != id || !w.isVisible || w.level != NoteWindow.desktopLevel) { stable = false }
        return "\(i == 0 ? "all" : "current"):onSpace=\(active),uncovered=\(w.occlusionState.contains(.visible))"
    }.joined(separator: "  ")
    if state != previous {
        print(String(format: "%.3fs", Date().timeIntervalSince(start)), state)
        previous = state
    }
}
try process.run()
var settle: Date?
while Date().timeIntervalSince(start) < 12 {
    if !process.isRunning {
        if settle == nil { settle = Date().addingTimeInterval(0.5) }
        if Date() > settle! { break }
    }
    let deadline = Date().addingTimeInterval(0.016)
    while Date() < deadline, let event = app.nextEvent(matching: .any, until: deadline, inMode: .default, dequeue: true) {
        app.sendEvent(event)
    }
    app.updateWindows()
    sample()
}
print("spaceChanges=\(spaceChanges) samples=\(samples) offSpace=\(inactive) levelAndWindowStable=\(stable)")
if process.isRunning || process.terminationStatus != 0 || spaceChanges < 2 || !stable ||
    inactive[0] != 0 || inactive[1] == 0 || !windows[1].isOnActiveSpace { exit(1) }
