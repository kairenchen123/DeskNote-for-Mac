import AppKit
import ServiceManagement

protocol LoginService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginService {}

enum DesktopScope: String, CaseIterable {
    case current, all

    var title: String {
        switch self {
        case .current: return "仅在当前桌面显示"
        case .all: return "在所有桌面显示"
        }
    }
}

/// The system owns login status. Defaults only record whether we have offered
/// the initial registration, so a later opt-out in System Settings is respected.
final class LaunchSettings: NSObject {
    private let defaults: UserDefaults
    private let service: LoginService
    private let quick: QuickNote
    private let initializedKey = "loginItemInitialized"
    private let restoreKey = "restoreDesktopNotes"
    private let shortcutOffKey = "disableQuickNote"
    private let scopeKey = "desktopScope"
    var onDesktopScopeChange: ((DesktopScope) -> Void)?

    init(quick: QuickNote, defaults: UserDefaults = .standard, service: LoginService = SMAppService.mainApp) {
        self.quick = quick
        self.defaults = defaults
        self.service = service
        super.init()
        defaults.register(defaults: [restoreKey: true])
    }

    var restoreNotes: Bool { defaults.bool(forKey: restoreKey) }
    var shortcutRequested: Bool { !defaults.bool(forKey: shortcutOffKey) }
    var desktopScope: DesktopScope {
        defaults.string(forKey: scopeKey).flatMap(DesktopScope.init(rawValue:)) ?? .current
    }

    func appendDesktopItems(to menu: NSMenu) {
        for scope in DesktopScope.allCases {
            let item = menu.addItem(withTitle: scope.title, action: #selector(selectDesktopScope(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = scope
            item.state = scope == desktopScope ? .on : .off
        }
    }

    @objc private func selectDesktopScope(_ sender: NSMenuItem) {
        guard let scope = sender.representedObject as? DesktopScope, scope != desktopScope else { return }
        defaults.set(scope.rawValue, forKey: scopeKey)
        for item in sender.menu?.items ?? [] where item.representedObject is DesktopScope {
            item.state = item === sender ? .on : .off
        }
        onDesktopScopeChange?(scope)
    }

    func shouldRestore(_ note: Note) -> Bool {
        restoreNotes && !note.hidden && note.archived != true
    }

    func enableLoginByDefault() throws {
        guard !defaults.bool(forKey: initializedKey) else { return }
        let status = service.status
        if status != .enabled && status != .requiresApproval {
            try service.register()
        }
        defaults.set(true, forKey: initializedKey)
    }

    func start() {
        quick.setActive(shortcutRequested)
        // Only register the installed app, never a swift run executable.
        guard Bundle.main.bundleURL.pathExtension == "app",
              Bundle.main.bundleIdentifier == "local.desknote.mac" else { return }
        do { try enableLoginByDefault() }
        catch { reportLoginError(error) }
    }

    func appendItems(to menu: NSMenu) {
        let state = service.status
        let login = menu.addItem(withTitle: "登录时自动启动", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = state == .enabled ? .on : (state == .requiresApproval ? .mixed : .off)
        if state == .requiresApproval {
            menu.addItem(withTitle: "前往系统设置允许登录项…", action: #selector(openLoginSettings), keyEquivalent: "").target = self
        }
        let restore = menu.addItem(withTitle: "启动时恢复桌面便签", action: #selector(toggleRestore), keyEquivalent: "")
        restore.target = self
        restore.state = restoreNotes ? .on : .off
        restore.toolTip = "下次启动时恢复上次可见的便签，隐藏和归档的便签保持收起。"
        let shortcut = menu.addItem(withTitle: "启用全局快捷键  ⌥⌘N", action: #selector(toggleQuick), keyEquivalent: "")
        shortcut.target = self
        shortcut.state = quick.active ? .on : .off
        shortcut.toolTip = "在任何应用中按 ⌥⌘N 新建一张便签。"
    }

    @objc private func toggleRestore() { defaults.set(!restoreNotes, forKey: restoreKey) }

    @objc private func openLoginSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    @objc private func toggleLogin() {
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: openLoginSettings()
            default: try service.register()
            }
            defaults.set(true, forKey: initializedKey)
        } catch { reportLoginError(error) }
    }

    private func reportLoginError(_ error: Error) {
        let alert = NSAlert(error: error)
        alert.messageText = "无法更新 DeskNote 登录项"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "好")
        alert.addButton(withTitle: "打开登录项设置")
        if alert.runModal() == .alertSecondButtonReturn { openLoginSettings() }
    }

    @objc private func toggleQuick() {
        let enable = !quick.active
        if quick.setActive(enable) {
            defaults.set(!enable, forKey: shortcutOffKey)
        } else {
            let alert = NSAlert()
            alert.messageText = "无法注册 ⌥⌘N"
            alert.informativeText = "请检查快捷键是否已被其他应用占用。仍可使用菜单栏新建便签。"
            alert.runModal()
        }
    }
}
