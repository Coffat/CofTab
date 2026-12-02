import AppKit
import Foundation

public struct WindowItem: Identifiable, Equatable, @unchecked Sendable {
    public let id: CGWindowID
    public let pid: pid_t
    public let bundleIdentifier: String?
    public let appName: String
    public let title: String
    public let appIcon: NSImage?
    public var thumbnail: NSImage?
    public let isMinimized: Bool
    public let isHidden: Bool
    public let bounds: CGRect
    public let axWindow: AXUIElement?

    public init(
        id: CGWindowID,
        pid: pid_t,
        bundleIdentifier: String? = nil,
        appName: String,
        title: String,
        appIcon: NSImage?,
        thumbnail: NSImage? = nil,
        isMinimized: Bool = false,
        isHidden: Bool = false,
        bounds: CGRect = .zero,
        axWindow: AXUIElement? = nil
    ) {
        self.id = id
        self.pid = pid
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.title = title
        self.appIcon = appIcon
        self.thumbnail = thumbnail
        self.isMinimized = isMinimized
        self.isHidden = isHidden
        self.bounds = bounds
        self.axWindow = axWindow
    }

    public static func == (lhs: WindowItem, rhs: WindowItem) -> Bool {
        return lhs.id == rhs.id
    }
}
