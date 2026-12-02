import AppKit
import QuartzCore

public final class SwitcherPanel: NSPanel {
    public let state = SwitcherState()
    private var visualEffectView: NSVisualEffectView?
    private var switcherView: SwitcherView?

    public init() {
        let initialRect = NSRect(x: 0, y: 0, width: 820, height: 340)
        super.init(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.level = .floating
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        self.isReleasedWhenClosed = false

        let effect = NSVisualEffectView(frame: initialRect)
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.isEmphasized = false
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 22
        effect.layer?.cornerCurve = .continuous
        effect.layer?.masksToBounds = true
        effect.layer?.borderWidth = 1.0
        effect.layer?.borderColor = NSColor.white.withAlphaComponent(0.24).cgColor
        effect.autoresizingMask = [.width, .height]

        let view = SwitcherView(frame: initialRect, state: state)
        view.autoresizingMask = [.width, .height]
        effect.addSubview(view)

        self.contentView = effect
        self.visualEffectView = effect
        self.switcherView = view
    }

    public func present(
        windows: [WindowItem],
        selectedIndex: Int,
        isCompact: Bool,
        onSelect: @escaping (WindowItem) -> Void,
        onClose: @escaping (WindowItem) -> Void,
        onMinimize: @escaping (WindowItem) -> Void
    ) {
        state.windows = windows
        state.selectedIndex = selectedIndex
        state.isCompact = isCompact
        state.onSelect = onSelect
        state.onClose = onClose
        state.onMinimize = onMinimize

        let targetSize = NSSize(width: 820, height: isCompact ? 130 : 340)
        self.setContentSize(targetSize)
        switcherView?.reloadData(animated: false)

        positionOnActiveScreen()
        self.orderFrontRegardless()
    }

    public func updateSelectedIndex(_ index: Int) {
        state.selectedIndex = index
        switcherView?.updateSelection(animated: true)
    }

    public func updateThumbnail(id: CGWindowID, image: NSImage) {
        state.updateThumbnail(id: id, image: image)
        switcherView?.updateThumbnail(for: id, image: image)
    }

    public func removeWindow(at index: Int) {
        state.removeWindow(at: index)
        switcherView?.reloadData(animated: true)
    }

    public func dismiss() {
        self.orderOut(nil)
        state.windows = []
        state.onSelect = nil
        state.onClose = nil
        state.onMinimize = nil
        switcherView?.clearCards()
    }

    public func positionOnActiveScreen() {
        let mouseLocation = NSEvent.mouseLocation
        let screens = NSScreen.screens
        let targetScreen = screens.first(where: { NSPointInRect(mouseLocation, $0.frame) }) ?? NSScreen.main ?? screens.first

        guard let screen = targetScreen else { return }

        let screenFrame = screen.visibleFrame
        let x = round(screenFrame.midX - (self.frame.width / 2))
        let y = round(screenFrame.midY - (self.frame.height / 2))

        self.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
