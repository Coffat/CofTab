import AppKit
import Darwin

@MainActor
public final class MenuBarController: NSObject, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    public override init() {
        super.init()
        setupStatusItem()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem?.button {
            let image = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: "CofTab")
            image?.isTemplate = true
            button.image = image
        }

        buildMenu()
    }

    public func buildMenu() {
        let menu = NSMenu()

        let titleItem = NSMenuItem(title: "CofTab v1.0.0", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)

        let isTrusted = AccessibilityHelper.isProcessTrusted()
        let permTitle = isTrusted ? "✓ Quyền Trợ Năng: Đã cấp" : "⚠ Quyền Trợ Năng: Chưa cấp"
        let permItem = NSMenuItem(title: permTitle, action: #selector(handleOpenSettings), keyEquivalent: "")
        permItem.target = self
        menu.addItem(permItem)

        menu.addItem(NSMenuItem.separator())

        let settingsItem = NSMenuItem(title: "Cài đặt...", action: #selector(handleOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let toggleCompactItem = NSMenuItem(
            title: AppSettings.shared.isCompactMode ? "✓ Chế độ Compact List" : "Chế độ Compact List",
            action: #selector(handleToggleCompact),
            keyEquivalent: ""
        )
        toggleCompactItem.target = self
        menu.addItem(toggleCompactItem)

        menu.addItem(NSMenuItem.separator())

        let restartHookItem = NSMenuItem(title: "Khởi động lại Keyboard Hook", action: #selector(handleRestartHook), keyEquivalent: "r")
        restartHookItem.target = self
        menu.addItem(restartHookItem)

        let quitItem = NSMenuItem(title: "Thoát CofTab", action: #selector(handleQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    @objc public func handleOpenSettings() {
        openSettingsWindow()
    }

    public func openSettingsWindow() {
        if settingsWindow == nil {
            let rect = NSRect(x: 0, y: 0, width: 480, height: 420)
            let window = NSWindow(
                contentRect: rect,
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.center()
            window.title = "Cài đặt CofTab"
            window.contentView = SettingsView(frame: rect)
            window.isReleasedWhenClosed = false
            window.delegate = self
            self.settingsWindow = window
        } else if let view = settingsWindow?.contentView as? SettingsView {
            view.refreshState()
        }

        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func windowWillClose(_ notification: Notification) {
        settingsWindow?.contentView = nil
        settingsWindow = nil
        malloc_zone_pressure_relief(nil, 0)
    }

    @objc private func handleToggleCompact() {
        AppSettings.shared.isCompactMode.toggle()
        buildMenu()
    }

    @objc private func handleRestartHook() {
        KeyboardHookManager.shared.stop()
        _ = KeyboardHookManager.shared.start()
        buildMenu()
    }

    @objc private func handleQuit() {
        NSApplication.shared.terminate(nil)
    }
}
