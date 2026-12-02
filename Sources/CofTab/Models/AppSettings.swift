import AppKit
import Foundation

public enum ShortcutMode: String, CaseIterable, Identifiable {
    case commandTab = "Command + Tab"
    case optionTab = "Option + Tab"

    public var id: String { rawValue }
}

@MainActor
public final class AppSettings {
    public static let shared = AppSettings()

    private enum Keys {
        static let shortcutMode = "coftab_shortcut_mode"
        static let isCompactMode = "coftab_is_compact_mode"
        static let showAllSpaces = "coftab_show_all_spaces"
        static let showAllScreens = "coftab_show_all_screens"
        static let showDockIcon = "coftab_show_dock_icon"
    }

    public var shortcutMode: ShortcutMode {
        didSet {
            UserDefaults.standard.set(shortcutMode.rawValue, forKey: Keys.shortcutMode)
            KeyboardHookManager.shared.isCommandTabMode = (shortcutMode == .commandTab)
        }
    }

    public var isCompactMode: Bool {
        didSet {
            UserDefaults.standard.set(isCompactMode, forKey: Keys.isCompactMode)
        }
    }

    public var showAllSpaces: Bool {
        didSet {
            UserDefaults.standard.set(showAllSpaces, forKey: Keys.showAllSpaces)
        }
    }

    public var showAllScreens: Bool {
        didSet {
            UserDefaults.standard.set(showAllScreens, forKey: Keys.showAllScreens)
        }
    }

    public var showDockIcon: Bool {
        didSet {
            UserDefaults.standard.set(showDockIcon, forKey: Keys.showDockIcon)
            NSApp.setActivationPolicy(showDockIcon ? .regular : .accessory)
        }
    }

    private init() {
        let savedMode = UserDefaults.standard.string(forKey: Keys.shortcutMode) ?? ShortcutMode.commandTab.rawValue
        self.shortcutMode = ShortcutMode(rawValue: savedMode) ?? .commandTab
        self.isCompactMode = UserDefaults.standard.bool(forKey: Keys.isCompactMode)
        self.showAllSpaces = UserDefaults.standard.object(forKey: Keys.showAllSpaces) == nil ? true : UserDefaults.standard.bool(forKey: Keys.showAllSpaces)
        self.showAllScreens = UserDefaults.standard.object(forKey: Keys.showAllScreens) == nil ? true : UserDefaults.standard.bool(forKey: Keys.showAllScreens)
        self.showDockIcon = UserDefaults.standard.bool(forKey: Keys.showDockIcon)
    }
}
