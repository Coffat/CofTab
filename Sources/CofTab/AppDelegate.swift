import AppKit
import Foundation
import Darwin

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, KeyboardHookDelegate {
    private var menuBarController: MenuBarController?
    private var switcherPanel: SwitcherPanel?

    private var currentWindows: [WindowItem] = []
    private var selectedIndex: Int = 0
    private var permissionTimer: Timer?
    private var activeSessionId: UUID = UUID()

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Configure dock icon visibility
        NSApp.setActivationPolicy(AppSettings.shared.showDockIcon ? .regular : .accessory)

        // Initialize MenuBar only; switcherPanel is created on demand and destroyed on dismiss
        menuBarController = MenuBarController()

        // Setup keyboard hook
        KeyboardHookManager.shared.isCommandTabMode = (AppSettings.shared.shortcutMode == .commandTab)
        KeyboardHookManager.shared.delegate = self

        if AccessibilityHelper.isProcessTrusted() {
            _ = KeyboardHookManager.shared.start()
        } else {
            AccessibilityHelper.requestAccessibilityPermission()
            menuBarController?.openSettingsWindow()
            startPermissionMonitoring()
        }
    }

    private func startPermissionMonitoring() {
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                if AccessibilityHelper.isProcessTrusted() {
                    _ = KeyboardHookManager.shared.start()
                    self.menuBarController?.buildMenu()
                    timer.invalidate()
                    self.permissionTimer = nil
                }
            }
        }
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        menuBarController?.openSettingsWindow()
        return true
    }

    // MARK: - KeyboardHookDelegate

    public func onTriggerSwitcher(reverse: Bool) {
        let settings = AppSettings.shared
        activeSessionId = UUID()
        ThumbnailService.shared.beginSwitcherSession(id: activeSessionId)

        currentWindows = WindowService.shared.getWindows(
            showAllSpaces: settings.showAllSpaces,
            showAllScreens: settings.showAllScreens
        )

        guard !currentWindows.isEmpty else { return }

        KeyboardHookManager.shared.setSwitcherActive(true)

        if reverse {
            selectedIndex = currentWindows.count - 1
        } else {
            selectedIndex = currentWindows.count > 1 ? 1 : 0
        }

        presentPanel()

        if !settings.isCompactMode {
            loadThumbnailsAsync()
        }
    }

    public func onNavigateNext() {
        guard !currentWindows.isEmpty else { return }
        selectedIndex = (selectedIndex + 1) % currentWindows.count
        switcherPanel?.updateSelectedIndex(selectedIndex)
        ensureSelectedThumbnailLoaded()
    }

    public func onNavigatePrevious() {
        guard !currentWindows.isEmpty else { return }
        selectedIndex = (selectedIndex - 1 + currentWindows.count) % currentWindows.count
        switcherPanel?.updateSelectedIndex(selectedIndex)
        ensureSelectedThumbnailLoaded()
    }

    public func onNavigateRight() {
        onNavigateNext()
    }

    public func onNavigateLeft() {
        onNavigatePrevious()
    }

    public func onNavigateDown() {
        onNavigateNext()
    }

    public func onNavigateUp() {
        onNavigatePrevious()
    }

    private func destroySwitcherPanelAndFreeMemory() {
        switcherPanel?.dismiss()
        switcherPanel?.orderOut(nil)
        switcherPanel?.contentView = nil
        switcherPanel = nil
        currentWindows = []
        ThumbnailService.shared.purgeOnDismiss()
        malloc_zone_pressure_relief(nil, 0)
    }

    public func onCommitSelection() {
        activeSessionId = UUID()
        KeyboardHookManager.shared.setSwitcherActive(false)

        let validSelection = (selectedIndex >= 0 && selectedIndex < currentWindows.count) ? currentWindows[selectedIndex] : nil
        destroySwitcherPanelAndFreeMemory()

        if let selectedWindow = validSelection {
            WindowService.shared.focusWindow(selectedWindow)
        }
    }

    public func onCancelSwitcher() {
        activeSessionId = UUID()
        KeyboardHookManager.shared.setSwitcherActive(false)
        destroySwitcherPanelAndFreeMemory()
    }

    public func onCloseSelectedWindow() {
        guard selectedIndex >= 0 && selectedIndex < currentWindows.count else { return }
        let target = currentWindows[selectedIndex]
        WindowService.shared.closeWindow(target)

        currentWindows.remove(at: selectedIndex)
        switcherPanel?.removeWindow(at: selectedIndex)

        if currentWindows.isEmpty {
            onCancelSwitcher()
            return
        }
        if selectedIndex >= currentWindows.count {
            selectedIndex = currentWindows.count - 1
        }
        switcherPanel?.updateSelectedIndex(selectedIndex)
        ensureSelectedThumbnailLoaded()
    }

    public func onMinimizeSelectedWindow() {
        guard selectedIndex >= 0 && selectedIndex < currentWindows.count else { return }
        let target = currentWindows[selectedIndex]
        WindowService.shared.minimizeWindow(target)

        onNavigateNext()
    }

    // MARK: - UI Updates

    private func presentPanel() {
        let isCompact = AppSettings.shared.isCompactMode
        if switcherPanel == nil {
            switcherPanel = SwitcherPanel()
        }
        switcherPanel?.present(
            windows: currentWindows,
            selectedIndex: selectedIndex,
            isCompact: isCompact,
            onSelect: { [weak self] item in
                self?.handleDirectSelect(item)
            },
            onClose: { [weak self] item in
                self?.handleDirectClose(item)
            },
            onMinimize: { [weak self] item in
                self?.handleDirectMinimize(item)
            }
        )
    }

    private func handleDirectSelect(_ item: WindowItem) {
        activeSessionId = UUID()
        KeyboardHookManager.shared.setSwitcherActive(false)
        destroySwitcherPanelAndFreeMemory()
        WindowService.shared.focusWindow(item)
    }

    private func handleDirectClose(_ item: WindowItem) {
        WindowService.shared.closeWindow(item)
        if let idx = currentWindows.firstIndex(where: { $0.id == item.id }) {
            currentWindows.remove(at: idx)
            switcherPanel?.removeWindow(at: idx)
            if currentWindows.isEmpty {
                onCancelSwitcher()
                return
            }
            if selectedIndex >= currentWindows.count {
                selectedIndex = currentWindows.count - 1
            }
            switcherPanel?.updateSelectedIndex(selectedIndex)
            ensureSelectedThumbnailLoaded()
        }
    }

    private func handleDirectMinimize(_ item: WindowItem) {
        WindowService.shared.minimizeWindow(item)
        if let idx = currentWindows.firstIndex(where: { $0.id == item.id }) {
            selectedIndex = (idx + 1) % currentWindows.count
            switcherPanel?.updateSelectedIndex(selectedIndex)
            ensureSelectedThumbnailLoaded()
        }
    }

    private func ensureSelectedThumbnailLoaded() {
        guard !AppSettings.shared.isCompactMode else { return }
        guard selectedIndex >= 0 && selectedIndex < currentWindows.count else { return }

        let center = selectedIndex
        let windowsSnapshot = currentWindows
        let sessionId = activeSessionId

        var indicesToLoad: [Int] = []
        for offset in [0, 1, -1, 2, -2] {
            let idx = center + offset
            if idx >= 0 && idx < windowsSnapshot.count && windowsSnapshot[idx].thumbnail == nil {
                indicesToLoad.append(idx)
            }
        }
        guard !indicesToLoad.isEmpty else { return }

        DispatchQueue.global(qos: .userInteractive).async {
            for idx in indicesToLoad {
                guard ThumbnailService.shared.isSessionValid(sessionId) else { return }
                let win = windowsSnapshot[idx]
                autoreleasepool {
                    if let thumb = ThumbnailService.shared.getThumbnail(for: win.id, bounds: win.bounds, downsampleWidth: 260) {
                        DispatchQueue.main.async { [weak self] in
                            guard let self = self, self.activeSessionId == sessionId, self.switcherPanel?.isVisible == true else { return }
                            if let matchIdx = self.currentWindows.firstIndex(where: { $0.id == win.id }) {
                                self.currentWindows[matchIdx].thumbnail = thumb
                            }
                            self.switcherPanel?.updateThumbnail(id: win.id, image: thumb)
                        }
                    }
                }
            }
        }
    }

    private func loadThumbnailsAsync() {
        let windowsToFetch = currentWindows
        guard !windowsToFetch.isEmpty else { return }
        let currentSelected = selectedIndex
        let sessionId = activeSessionId

        DispatchQueue.global(qos: .userInteractive).async {
            var visibleIndices: [Int] = []
            let candidates = [
                currentSelected,
                currentSelected + 1,
                currentSelected - 1,
                currentSelected + 2,
                currentSelected - 2,
                currentSelected + 3,
                currentSelected - 3
            ]

            for c in candidates {
                if c >= 0 && c < windowsToFetch.count && !visibleIndices.contains(c) {
                    visibleIndices.append(c)
                }
            }

            for idx in visibleIndices {
                guard ThumbnailService.shared.isSessionValid(sessionId) else { return }

                autoreleasepool {
                    let win = windowsToFetch[idx]
                    if let thumb = ThumbnailService.shared.getThumbnail(for: win.id, bounds: win.bounds, downsampleWidth: 260) {
                        DispatchQueue.main.async { [weak self] in
                            guard let self = self, self.activeSessionId == sessionId, self.switcherPanel?.isVisible == true else { return }
                            if let matchIdx = self.currentWindows.firstIndex(where: { $0.id == win.id }) {
                                self.currentWindows[matchIdx].thumbnail = thumb
                            }
                            self.switcherPanel?.updateThumbnail(id: win.id, image: thumb)
                        }
                    }
                }
            }
        }
    }
}
