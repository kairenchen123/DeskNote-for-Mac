import AppKit

struct DeleteConfirmation {
    private let defaults: UserDefaults
    private let skipKey = "skipDeleteConfirmation"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var enabled: Bool {
        get { !defaults.bool(forKey: skipKey) }
        nonmutating set { defaults.set(!newValue, forKey: skipKey) }
    }

    func allowsDeletion(of title: String,
                        present: (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) -> Bool {
        guard enabled else { return true }
        let alert = NSAlert()
        alert.messageText = "删除「\(title)」？"
        alert.informativeText = "删除后无法撤销。可在菜单栏的 DeskNote 中重新开启“删除前确认”。"
        alert.addButton(withTitle: "取消").keyEquivalent = "\r"
        alert.addButton(withTitle: "删除").hasDestructiveAction = true
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "以后删除便签时不再询问"
        guard present(alert) == .alertSecondButtonReturn else { return false }
        if alert.suppressionButton?.state == .on { enabled = false }
        return true
    }
}
