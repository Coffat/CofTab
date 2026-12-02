import AppKit
import Foundation

@MainActor
public final class SwitcherState {
    public var windows: [WindowItem] = []
    public var selectedIndex: Int = 0
    public var isCompact: Bool = false

    public var onSelect: ((WindowItem) -> Void)?
    public var onClose: ((WindowItem) -> Void)?
    public var onMinimize: ((WindowItem) -> Void)?

    public init() {}

    public func updateThumbnail(id: CGWindowID, image: NSImage) {
        guard let index = windows.firstIndex(where: { $0.id == id }) else { return }
        windows[index].thumbnail = image
    }

    public func removeWindow(at index: Int) {
        guard index >= 0 && index < windows.count else { return }
        windows.remove(at: index)
        if windows.isEmpty {
            selectedIndex = 0
        } else if selectedIndex >= windows.count {
            selectedIndex = windows.count - 1
        }
    }
}
