import AppKit
import CoreGraphics

@MainActor
public protocol KeyboardHookDelegate: AnyObject {
    func onTriggerSwitcher(reverse: Bool)
    func onNavigateNext()
    func onNavigatePrevious()
    func onNavigateUp()
    func onNavigateDown()
    func onNavigateLeft()
    func onNavigateRight()
    func onCommitSelection()
    func onCancelSwitcher()
    func onCloseSelectedWindow()
    func onMinimizeSelectedWindow()
}

public final class KeyboardHookManager {
    public static let shared = KeyboardHookManager()

    public weak var delegate: KeyboardHookDelegate?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    public private(set) var isSwitcherActive = false

    // Key codes
    private let kVK_Tab: UInt16 = 48
    private let kVK_Escape: UInt16 = 53
    private let kVK_Return: UInt16 = 36
    private let kVK_Space: UInt16 = 49
    private let kVK_LeftArrow: UInt16 = 123
    private let kVK_RightArrow: UInt16 = 124
    private let kVK_DownArrow: UInt16 = 125
    private let kVK_UpArrow: UInt16 = 126
    private let kVK_ANSI_Q: UInt16 = 12
    private let kVK_ANSI_W: UInt16 = 13
    private let kVK_ANSI_M: UInt16 = 46

    public var isCommandTabMode: Bool = true

    private init() {}

    public func setSwitcherActive(_ active: Bool) {
        self.isSwitcherActive = active
    }

    public func start() -> Bool {
        guard eventTap == nil else { return true }

        let eventMask = (1 << CGEventType.keyDown.rawValue) |
                        (1 << CGEventType.keyUp.rawValue) |
                        (1 << CGEventType.flagsChanged.rawValue)

        let observer = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: { (proxy, type, event, refcon) -> Unmanaged<CGEvent>? in
                guard let refcon = refcon else {
                    return Unmanaged.passRetained(event)
                }
                let manager = Unmanaged<KeyboardHookManager>.fromOpaque(refcon).takeUnretainedValue()
                return manager.handleEvent(proxy: proxy, type: type, event: event)
            },
            userInfo: observer
        ) else {
            return false
        }

        self.eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    public func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
                self.runLoopSource = nil
            }
            self.eventTap = nil
        }
        isSwitcherActive = false
    }

    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // If event tap was disabled by timeout, re-enable it
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passRetained(event)
        }

        let flags = event.flags
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let isCmdMode = isCommandTabMode
        let modifierHeld = isCmdMode ? flags.contains(.maskCommand) : flags.contains(.maskAlternate)

        // 1. Check if modifier key was released while switcher is active
        if type == .flagsChanged {
            if isSwitcherActive && !modifierHeld {
                // User released the Command/Option key -> commit selection!
                DispatchQueue.main.async { [weak self] in
                    self?.delegate?.onCommitSelection()
                }
            }
            return Unmanaged.passRetained(event)
        }

        guard type == .keyDown else {
            return Unmanaged.passRetained(event)
        }

        // 2. Initial trigger
        if !isSwitcherActive {
            if keyCode == kVK_Tab && modifierHeld {
                let isShift = flags.contains(.maskShift)
                DispatchQueue.main.async { [weak self] in
                    self?.delegate?.onTriggerSwitcher(reverse: isShift)
                }
                // Suppress event to prevent macOS default switcher
                return nil
            }
            return Unmanaged.passRetained(event)
        }

        // 3. Switcher is already active: handle navigation and actions
        switch keyCode {
        case kVK_Tab:
            let isShift = flags.contains(.maskShift)
            DispatchQueue.main.async { [weak self] in
                if isShift {
                    self?.delegate?.onNavigatePrevious()
                } else {
                    self?.delegate?.onNavigateNext()
                }
            }
            return nil

        case kVK_RightArrow:
            DispatchQueue.main.async { [weak self] in
                self?.delegate?.onNavigateRight()
            }
            return nil

        case kVK_LeftArrow:
            DispatchQueue.main.async { [weak self] in
                self?.delegate?.onNavigateLeft()
            }
            return nil

        case kVK_UpArrow:
            DispatchQueue.main.async { [weak self] in
                self?.delegate?.onNavigateUp()
            }
            return nil

        case kVK_DownArrow:
            DispatchQueue.main.async { [weak self] in
                self?.delegate?.onNavigateDown()
            }
            return nil

        case kVK_ANSI_W, kVK_ANSI_Q:
            DispatchQueue.main.async { [weak self] in
                self?.delegate?.onCloseSelectedWindow()
            }
            return nil

        case kVK_ANSI_M:
            DispatchQueue.main.async { [weak self] in
                self?.delegate?.onMinimizeSelectedWindow()
            }
            return nil

        case kVK_Return, kVK_Space:
            DispatchQueue.main.async { [weak self] in
                self?.delegate?.onCommitSelection()
            }
            return nil

        case kVK_Escape:
            DispatchQueue.main.async { [weak self] in
                self?.delegate?.onCancelSwitcher()
            }
            return nil

        default:
            return Unmanaged.passRetained(event)
        }
    }
}
