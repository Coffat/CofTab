import AppKit
import CoreGraphics
import Darwin

public final class ThumbnailService: @unchecked Sendable {
    public static let shared = ThumbnailService()

    private let cache = NSCache<NSNumber, NSImage>()
    private let sessionLock = NSLock()
    private var currentSessionId: UUID?

    private init() {
        cache.countLimit = 12
        cache.totalCostLimit = 8 * 1024 * 1024 // 8 MB RAM limit
    }

    /// Prepares for a new switcher appearance by clearing stale cache so previews are always real-time
    @discardableResult
    public func beginSwitcherSession(id: UUID = UUID()) -> UUID {
        sessionLock.lock()
        defer { sessionLock.unlock() }
        currentSessionId = id
        cache.removeAllObjects()
        return id
    }

    /// Checks if a session UUID is still the currently active session
    public func isSessionValid(_ id: UUID) -> Bool {
        sessionLock.lock()
        defer { sessionLock.unlock() }
        return currentSessionId == id
    }

    /// Releases memory when the switcher closes to keep background RAM footprint ultra-low (<15MB)
    public func purgeOnDismiss() {
        sessionLock.lock()
        currentSessionId = nil
        cache.removeAllObjects()
        sessionLock.unlock()
        malloc_zone_pressure_relief(nil, 0)
    }

    /// Captures a fresh real-time thumbnail for a window, raster downsampled using CGContext
    /// inside an autoreleasepool to immediately free full-res CGImage buffers.
    public func getThumbnail(for windowID: CGWindowID, bounds: CGRect? = nil, downsampleWidth: CGFloat = 260) -> NSImage? {
        let key = NSNumber(value: windowID)

        if let cached = cache.object(forKey: key) {
            return cached
        }

        return autoreleasepool {
            let options: CGWindowImageOption = [.boundsIgnoreFraming, .bestResolution]
            var cgImage = CGWindowListCreateImage(.null, .optionIncludingWindow, windowID, options)

            if cgImage == nil, let bounds = bounds, bounds.width > 50 && bounds.height > 50 {
                cgImage = CGWindowListCreateImage(bounds, .optionIncludingWindow, windowID, options)
            }

            guard let validCgImage = cgImage else { return nil }

            let actualWidth = CGFloat(validCgImage.width)
            let actualHeight = CGFloat(validCgImage.height)
            guard actualWidth > 20 && actualHeight > 20 else { return nil }

            let aspectRatio = actualHeight / actualWidth
            let targetWidth = min(actualWidth, downsampleWidth)
            let targetHeight = max(1.0, targetWidth * aspectRatio)

            // Rasterize at 1.6x scale (~416px wide for 260pt card) for crisp display with minimal memory (~400KB)
            let scale: CGFloat = 1.6
            let destWidth = max(1, Int(targetWidth * scale))
            let destHeight = max(1, Int(targetHeight * scale))

            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

            guard let context = CGContext(
                data: nil,
                width: destWidth,
                height: destHeight,
                bitsPerComponent: 8,
                bytesPerRow: destWidth * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else {
                return nil
            }

            context.interpolationQuality = .medium
            context.draw(validCgImage, in: CGRect(x: 0, y: 0, width: destWidth, height: destHeight))

            guard let resizedCgImage = context.makeImage() else { return nil }

            let image = NSImage(cgImage: resizedCgImage, size: NSSize(width: targetWidth, height: targetHeight))
            let byteCost = destWidth * destHeight * 4

            cache.setObject(image, forKey: key, cost: byteCost)

            return image
        }
    }

    public func clearCache() {
        purgeOnDismiss()
    }
}
