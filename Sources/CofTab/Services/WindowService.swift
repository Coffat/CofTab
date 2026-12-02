import AppKit
import ApplicationServices
import CoreGraphics

// Private CoreGraphics / Accessibility SPI to extract exact CGWindowID from an AXUIElement
@_silgen_name("_AXUIElementGetWindow")
func _AXUIElementGetWindow(_ element: AXUIElement, _ identifier: UnsafeMutablePointer<CGWindowID>) -> AXError

public final class WindowService: @unchecked Sendable {
    public static let shared = WindowService()

    private let lock = NSLock()
    private var mruWindowIDs: [CGWindowID] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var smallIconCache: [pid_t: NSImage] = [:]

    // Batch attributes for single IPC round-trip
    private let batchAttributes = [
        kAXRoleAttribute as CFString,
        kAXSubroleAttribute as CFString,
        kAXTitleAttribute as CFString,
        kAXPositionAttribute as CFString,
        kAXSizeAttribute as CFString,
        kAXMinimizedAttribute as CFString
    ] as CFArray

    private init() {
        setupWorkspaceMonitoring()
    }

    deinit {
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    /// Monitors application focus and lifecycle changes to maintain a live MRU stack and evict terminated app icons
    public func setupWorkspaceMonitoring() {
        let center = NSWorkspace.shared.notificationCenter

        let activateObs = center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            autoreleasepool {
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self?.recordActiveWindowOfApp(app.processIdentifier)
            }
        }

        let terminateObs = center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            autoreleasepool {
                guard let self = self,
                      let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self.lock.lock()
                self.smallIconCache.removeValue(forKey: app.processIdentifier)
                self.lock.unlock()
            }
        }

        workspaceObservers = [activateObs, terminateObs]
    }

    /// Downsamples an application's icon into a tiny 64x64 pixel bitmap (~16KB) and discards full-res .icns representations
    private func getSmallAppIcon(for app: NSRunningApplication) -> NSImage? {
        let pid = app.processIdentifier
        lock.lock()
        if let cached = smallIconCache[pid] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let smallIcon: NSImage? = autoreleasepool {
            guard let rawIcon = app.icon else { return nil }
            let pixelSize = 64
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

            guard let context = CGContext(
                data: nil,
                width: pixelSize,
                height: pixelSize,
                bitsPerComponent: 8,
                bytesPerRow: pixelSize * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else {
                return nil
            }

            context.interpolationQuality = .high
            var rect = NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize)
            if let cgImg = rawIcon.cgImage(forProposedRect: &rect, context: nil, hints: nil) {
                context.draw(cgImg, in: CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
            } else {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
                rawIcon.draw(in: rect)
                NSGraphicsContext.restoreGraphicsState()
            }

            guard let downsampledCG = context.makeImage() else { return nil }
            return NSImage(cgImage: downsampledCG, size: NSSize(width: 32, height: 32))
        }

        if let icon = smallIcon {
            lock.lock()
            smallIconCache[pid] = icon
            lock.unlock()
        }

        return smallIcon
    }

    /// Queries the currently focused window of an active application and records it to the top of MRU
    private func recordActiveWindowOfApp(_ pid: pid_t) {
        guard pid != ProcessInfo.processInfo.processIdentifier else { return }
        let appElement = AXUIElementCreateApplication(pid)
        var focusedWindowRef: AnyObject?
        let result = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindowRef)
        guard result == .success, let axWin = focusedWindowRef else { return }

        var winID: CGWindowID = 0
        if _AXUIElementGetWindow(axWin as! AXUIElement, &winID) == .success, winID > 0 {
            recordWindowFocus(winID)
        }
    }

    /// Records that a window was focused, moving it to front of the MRU stack
    public func recordWindowFocus(_ windowID: CGWindowID) {
        lock.lock()
        defer { lock.unlock() }
        mruWindowIDs.removeAll(where: { $0 == windowID })
        mruWindowIDs.insert(windowID, at: 0)
    }

    /// Fetches user windows on demand using fast batch Accessibility IPC.
    public func getWindows(showAllSpaces: Bool = true, showAllScreens: Bool = true) -> [WindowItem] {
        lock.lock()
        let currentMRU = mruWindowIDs
        lock.unlock()

        let scanned = scanWindows()
        return reorderWindowsByMRU(scanned, mru: currentMRU)
    }

    /// High-performance window scanner utilizing batch IPC and _AXUIElementGetWindow
    private func scanWindows() -> [WindowItem] {
        return autoreleasepool {
            let runningApps = NSWorkspace.shared.runningApplications.filter {
                $0.activationPolicy == .regular && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
            }
            let runningAppsByPID = Dictionary(uniqueKeysWithValues: runningApps.map { ($0.processIdentifier, $0) })

            // Get CGWindow list for WindowServer Z-order mapping
            guard let windowInfoList = CGWindowListCopyWindowInfo([.excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
                return []
            }

            var zIndexByWindowID: [CGWindowID: Int] = [:]
            var cgWindowsByPID: [pid_t: [[String: Any]]] = [:]

            for (index, info) in windowInfoList.enumerated() {
                let layer = info[kCGWindowLayer as String] as? Int ?? 0
                guard layer == 0 else { continue }

                if let winID = info[kCGWindowNumber as String] as? CGWindowID {
                    zIndexByWindowID[winID] = index
                }

                if let pid = info[kCGWindowOwnerPID as String] as? pid_t, runningAppsByPID[pid] != nil {
                    cgWindowsByPID[pid, default: []].append(info)
                }
            }

            var items: [WindowItem] = []
            var processedWindowIDs = Set<CGWindowID>()

            for app in runningApps {
                let pid = app.processIdentifier
                let appElement = AXUIElementCreateApplication(pid)

                var windowsRef: AnyObject?
                let axResult = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)

                guard axResult == .success, let axWindows = windowsRef as? [AXUIElement] else {
                    continue
                }

                let appCGWindows = cgWindowsByPID[pid] ?? []
                let smallIcon = getSmallAppIcon(for: app)
                let appName = app.localizedName ?? "App"
                let bundleID = app.bundleIdentifier
                let isAppHidden = app.isHidden

                for axWin in axWindows {
                    // 1. Direct CGWindowID via _AXUIElementGetWindow (fast SPI)
                    var resolvedWinID: CGWindowID = 0
                    let idResult = _AXUIElementGetWindow(axWin, &resolvedWinID)

                    // 2. Batch fetch 6 attributes in a SINGLE IPC round-trip
                    var valuesRef: CFArray?
                    let batchResult = AXUIElementCopyMultipleAttributeValues(
                        axWin,
                        batchAttributes,
                        AXCopyMultipleAttributeOptions(rawValue: 0),
                        &valuesRef
                    )

                    var role = ""
                    var subrole: String? = nil
                    var windowTitle = ""
                    var axPos = CGPoint.zero
                    var axSize = CGSize.zero
                    var isMinimized = false

                    if batchResult == .success, let values = valuesRef as? [AnyObject], values.count >= 6 {
                        if let r = values[0] as? String { role = r }
                        if let s = values[1] as? String { subrole = s }
                        if let t = values[2] as? String { windowTitle = t.trimmingCharacters(in: .whitespacesAndNewlines) }
                        if CFGetTypeID(values[3]) == AXValueGetTypeID() {
                            AXValueGetValue(values[3] as! AXValue, .cgPoint, &axPos)
                        }
                        if CFGetTypeID(values[4]) == AXValueGetTypeID() {
                            AXValueGetValue(values[4] as! AXValue, .cgSize, &axSize)
                        }
                        if let m = values[5] as? Bool { isMinimized = m }
                    } else {
                        // Fallback to individual attribute checks
                        var roleRef: AnyObject?
                        if AXUIElementCopyAttributeValue(axWin, kAXRoleAttribute as CFString, &roleRef) == .success,
                           let r = roleRef as? String {
                            role = r
                        }
                        var titleRef: AnyObject?
                        if AXUIElementCopyAttributeValue(axWin, kAXTitleAttribute as CFString, &titleRef) == .success,
                           let t = titleRef as? String {
                            windowTitle = t.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                        var posVal: AnyObject?
                        var sizeVal: AnyObject?
                        if AXUIElementCopyAttributeValue(axWin, kAXPositionAttribute as CFString, &posVal) == .success, let pv = posVal {
                            AXValueGetValue(pv as! AXValue, .cgPoint, &axPos)
                        }
                        if AXUIElementCopyAttributeValue(axWin, kAXSizeAttribute as CFString, &sizeVal) == .success, let sv = sizeVal {
                            AXValueGetValue(sv as! AXValue, .cgSize, &axSize)
                        }
                        var minRef: AnyObject?
                        if AXUIElementCopyAttributeValue(axWin, kAXMinimizedAttribute as CFString, &minRef) == .success,
                           let m = minRef as? Bool {
                            isMinimized = m
                        }
                    }

                    // Filter out non-windows
                    if !role.isEmpty && role != (kAXWindowRole as String) {
                        continue
                    }

                    if let sub = subrole, sub == "AXFloatingWindow" || sub == "AXSystemDialog" || sub == "AXMenu" {
                        continue
                    }

                    // Filter out zero-size or tiny helper widgets
                    if axSize.width > 0 && axSize.height > 0 && (axSize.width < 160 || axSize.height < 120) {
                        continue
                    }

                    var matchedBounds = CGRect(x: axPos.x, y: axPos.y, width: axSize.width, height: axSize.height)

                    if idResult == .success && resolvedWinID > 0 {
                        processedWindowIDs.insert(resolvedWinID)

                        if let cg = appCGWindows.first(where: { ($0[kCGWindowNumber as String] as? CGWindowID) == resolvedWinID }) {
                            let boundsDict = cg[kCGWindowBounds as String] as? [String: Any] ?? [:]
                            let cgX = boundsDict["X"] as? CGFloat ?? axPos.x
                            let cgY = boundsDict["Y"] as? CGFloat ?? axPos.y
                            let cgW = boundsDict["Width"] as? CGFloat ?? axSize.width
                            let cgH = boundsDict["Height"] as? CGFloat ?? axSize.height
                            matchedBounds = CGRect(x: cgX, y: cgY, width: cgW, height: cgH)
                        }
                    } else {
                        if let matchedCG = findBestMatchingCGWindow(cgWindows: appCGWindows, axPos: axPos, axSize: axSize, title: windowTitle, usedIDs: processedWindowIDs),
                           let id = matchedCG[kCGWindowNumber as String] as? CGWindowID {
                            resolvedWinID = id
                            processedWindowIDs.insert(id)
                        } else {
                            resolvedWinID = CGWindowID(pid)
                        }
                    }

                    let displayTitle = windowTitle.isEmpty ? appName : windowTitle

                    let item = WindowItem(
                        id: resolvedWinID,
                        pid: pid,
                        bundleIdentifier: bundleID,
                        appName: appName,
                        title: displayTitle,
                        appIcon: smallIcon,
                        thumbnail: nil,
                        isMinimized: isMinimized,
                        isHidden: isAppHidden,
                        bounds: matchedBounds,
                        axWindow: axWin
                    )

                    items.append(item)
                }
            }

            return items
        }
    }

    /// Reorders windows prioritizing MRU stack, followed by WindowServer Z-order
    private func reorderWindowsByMRU(_ windows: [WindowItem], mru: [CGWindowID]) -> [WindowItem] {
        let mruIndexMap = Dictionary(uniqueKeysWithValues: mru.enumerated().map { ($0.element, $0.offset) })

        var visible: [(item: WindowItem, rank: Int)] = []
        var minimized: [(item: WindowItem, rank: Int)] = []

        for win in windows {
            let rank = mruIndexMap[win.id] ?? 9999
            if win.isMinimized || win.isHidden {
                minimized.append((win, rank))
            } else {
                visible.append((win, rank))
            }
        }

        let sortedVisible = visible.sorted { $0.rank < $1.rank }.map { $0.item }
        let sortedMinimized = minimized.sorted { $0.rank < $1.rank }.map { $0.item }

        return sortedVisible + sortedMinimized
    }

    /// Finds fallback matching CGWindow by comparing geometry
    private func findBestMatchingCGWindow(
        cgWindows: [[String: Any]],
        axPos: CGPoint,
        axSize: CGSize,
        title: String,
        usedIDs: Set<CGWindowID>
    ) -> [String: Any]? {
        if axSize.width > 0 && axSize.height > 0 {
            for cg in cgWindows {
                guard let id = cg[kCGWindowNumber as String] as? CGWindowID, !usedIDs.contains(id) else { continue }
                let boundsDict = cg[kCGWindowBounds as String] as? [String: Any] ?? [:]
                let cgX = boundsDict["X"] as? CGFloat ?? 0
                let cgY = boundsDict["Y"] as? CGFloat ?? 0
                let cgW = boundsDict["Width"] as? CGFloat ?? 0
                let cgH = boundsDict["Height"] as? CGFloat ?? 0

                if abs(cgX - axPos.x) < 25 &&
                   abs(cgY - axPos.y) < 35 &&
                   abs(cgW - axSize.width) < 25 &&
                   abs(cgH - axSize.height) < 35 {
                    return cg
                }
            }
        }

        if !title.isEmpty {
            for cg in cgWindows {
                guard let id = cg[kCGWindowNumber as String] as? CGWindowID, !usedIDs.contains(id) else { continue }
                if let name = cg[kCGWindowName as String] as? String, name == title {
                    return cg
                }
            }
        }

        for cg in cgWindows {
            guard let id = cg[kCGWindowNumber as String] as? CGWindowID, !usedIDs.contains(id) else { continue }
            let boundsDict = cg[kCGWindowBounds as String] as? [String: Any] ?? [:]
            let w = boundsDict["Width"] as? CGFloat ?? 0
            let h = boundsDict["Height"] as? CGFloat ?? 0
            if w >= 160 && h >= 120 {
                return cg
            }
        }

        return nil
    }

    /// Focuses and raises the selected window to the front, reliably switching between multiple Chrome/Chromium windows.
    public func focusWindow(_ window: WindowItem) {
        guard let app = NSRunningApplication(processIdentifier: window.pid) else { return }

        // 1. Unhide application if hidden
        if app.isHidden {
            app.unhide()
        }

        let appElement = AXUIElementCreateApplication(window.pid)

        // 2. Accessibility: Raise and focus specific window
        if let axWin = window.axWindow {
            var minVal: AnyObject?
            if AXUIElementCopyAttributeValue(axWin, kAXMinimizedAttribute as CFString, &minVal) == .success,
               let isMin = minVal as? Bool, isMin {
                AXUIElementSetAttributeValue(axWin, kAXMinimizedAttribute as CFString, false as CFTypeRef)
            }

            AXUIElementSetAttributeValue(appElement, kAXMainWindowAttribute as CFString, axWin)
            AXUIElementSetAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, axWin)
            AXUIElementSetAttributeValue(axWin, kAXMainAttribute as CFString, true as CFTypeRef)
            AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
        }

        // 3. Make application frontmost in Accessibility
        AXUIElementSetAttributeValue(appElement, kAXFrontmostAttribute as CFString, true as CFTypeRef)

        // 4. Activate application WITHOUT .activateAllWindows
        app.activate(options: [.activateIgnoringOtherApps])

        // 5. Chromium / Google Chrome / Brave / Edge AppleScript targeting for multi-window switching
        let bundleID = (window.bundleIdentifier ?? app.bundleIdentifier ?? "").lowercased()
        if bundleID.contains("google.chrome") || bundleID.contains("chromium") || bundleID.contains("brave") || bundleID.contains("microsoft.edge") {
            bringChromiumWindowToFront(window: window, bundleID: bundleID)
        }

        recordWindowFocus(window.id)
    }

    /// Sets index of window to 1 via AppleScript for Chromium-based browsers, guaranteeing exact window activation
    private func bringChromiumWindowToFront(window: WindowItem, bundleID: String) {
        let safeTitle = window.title.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application id "\(bundleID)"
            repeat with w in windows
                if title of w contains "\(safeTitle)" then
                    set index of w to 1
                    exit repeat
                end if
            end repeat
        end tell
        """
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
        }
    }

    /// Closes the selected window
    public func closeWindow(_ window: WindowItem) {
        if let axWin = window.axWindow {
            var closeButtonRef: AnyObject?
            if AXUIElementCopyAttributeValue(axWin, kAXCloseButtonAttribute as CFString, &closeButtonRef) == .success,
               let closeButton = closeButtonRef {
                let buttonElement = closeButton as! AXUIElement
                AXUIElementPerformAction(buttonElement, kAXPressAction as CFString)
            }
        }
    }

    /// Minimizes the selected window
    public func minimizeWindow(_ window: WindowItem) {
        if let axWin = window.axWindow {
            AXUIElementSetAttributeValue(axWin, kAXMinimizedAttribute as CFString, true as CFTypeRef)
        }
    }
}
