import AppKit

@MainActor
public final class SettingsView: NSView {
    private let axStatusDot = NSView()
    private let axStatusLabel = NSTextField(labelWithString: "")
    private let axOpenBtn = NSButton()
    private let axRestartBtn = NSButton()

    private let screenStatusDot = NSView()
    private let screenStatusLabel = NSTextField(labelWithString: "")
    private let screenGrantBtn = NSButton()

    private let shortcutSegment = NSSegmentedControl()
    private let shortcutDescLabel = NSTextField(wrappingLabelWithString: "")

    private let dockCheckbox = NSButton(checkboxWithTitle: "Hiển thị biểu tượng trên thanh Dock", target: nil, action: nil)
    private let compactCheckbox = NSButton(checkboxWithTitle: "Chế độ danh sách thu gọn (Compact List - Không tải thumbnail)", target: nil, action: nil)
    private let allScreensCheckbox = NSButton(checkboxWithTitle: "Hiển thị cửa sổ trên tất cả Màn hình", target: nil, action: nil)
    private let allSpacesCheckbox = NSButton(checkboxWithTitle: "Hiển thị cửa sổ trên tất cả Spaces (màn hình ảo)", target: nil, action: nil)

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
        refreshState()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        let pad: CGFloat = 22
        let w: CGFloat = 480
        var y: CGFloat = 390

        // Header
        let iconView = NSImageView(frame: NSRect(x: pad, y: y - 34, width: 44, height: 44))
        if let url = Bundle.main.url(forResource: "app_icon", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            iconView.image = img
        } else {
            iconView.image = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: "CofTab")
        }
        iconView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(iconView)

        let titleLabel = NSTextField(labelWithString: "CofTab")
        titleLabel.font = NSFont.systemFont(ofSize: 18, weight: .bold)
        titleLabel.frame = NSRect(x: pad + 56, y: y - 12, width: 250, height: 22)
        addSubview(titleLabel)

        let subLabel = NSTextField(labelWithString: "Window Switcher siêu nhẹ Pure AppKit (<15MB RAM)")
        subLabel.font = NSFont.systemFont(ofSize: 11)
        subLabel.textColor = .secondaryLabelColor
        subLabel.frame = NSRect(x: pad + 56, y: y - 30, width: 350, height: 16)
        addSubview(subLabel)

        y -= 48
        addDivider(atY: y, width: w - pad * 2, x: pad)

        // Accessibility Section
        y -= 26
        let axHeader = NSTextField(labelWithString: "Quyền Trợ Năng (Accessibility)")
        axHeader.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        axHeader.frame = NSRect(x: pad, y: y, width: 300, height: 18)
        addSubview(axHeader)

        y -= 26
        axStatusDot.wantsLayer = true
        axStatusDot.layer?.cornerRadius = 5
        axStatusDot.frame = NSRect(x: pad, y: y + 4, width: 10, height: 10)
        addSubview(axStatusDot)

        axStatusLabel.font = NSFont.systemFont(ofSize: 12)
        axStatusLabel.frame = NSRect(x: pad + 16, y: y, width: 230, height: 18)
        addSubview(axStatusLabel)

        axOpenBtn.title = "Mở Cài Đặt"
        axOpenBtn.bezelStyle = .rounded
        axOpenBtn.target = self
        axOpenBtn.action = #selector(handleOpenAX)
        axOpenBtn.frame = NSRect(x: w - pad - 195, y: y - 4, width: 95, height: 26)
        addSubview(axOpenBtn)

        axRestartBtn.title = "Khởi động lại"
        axRestartBtn.bezelStyle = .rounded
        axRestartBtn.target = self
        axRestartBtn.action = #selector(handleRelaunch)
        axRestartBtn.frame = NSRect(x: w - pad - 95, y: y - 4, width: 95, height: 26)
        addSubview(axRestartBtn)

        // Screen Recording Section
        y -= 34
        let scHeader = NSTextField(labelWithString: "Quyền Ghi Màn Hình (Live Thumbnail)")
        scHeader.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        scHeader.frame = NSRect(x: pad, y: y, width: 300, height: 18)
        addSubview(scHeader)

        y -= 26
        screenStatusDot.wantsLayer = true
        screenStatusDot.layer?.cornerRadius = 5
        screenStatusDot.frame = NSRect(x: pad, y: y + 4, width: 10, height: 10)
        addSubview(screenStatusDot)

        screenStatusLabel.font = NSFont.systemFont(ofSize: 12)
        screenStatusLabel.frame = NSRect(x: pad + 16, y: y, width: 280, height: 18)
        addSubview(screenStatusLabel)

        screenGrantBtn.title = "Cấp quyền"
        screenGrantBtn.bezelStyle = .rounded
        screenGrantBtn.target = self
        screenGrantBtn.action = #selector(handleOpenScreenCapture)
        screenGrantBtn.frame = NSRect(x: w - pad - 95, y: y - 4, width: 95, height: 26)
        addSubview(screenGrantBtn)

        y -= 16
        addDivider(atY: y, width: w - pad * 2, x: pad)

        // Shortcut Mode
        y -= 26
        let scModeHeader = NSTextField(labelWithString: "Phím tắt kích hoạt")
        scModeHeader.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        scModeHeader.frame = NSRect(x: pad, y: y, width: 200, height: 18)
        addSubview(scModeHeader)

        shortcutSegment.segmentCount = 2
        shortcutSegment.setLabel(ShortcutMode.commandTab.rawValue, forSegment: 0)
        shortcutSegment.setLabel(ShortcutMode.optionTab.rawValue, forSegment: 1)
        shortcutSegment.target = self
        shortcutSegment.action = #selector(handleShortcutChanged)
        shortcutSegment.frame = NSRect(x: w - pad - 240, y: y - 3, width: 240, height: 24)
        addSubview(shortcutSegment)

        y -= 32
        shortcutDescLabel.font = NSFont.systemFont(ofSize: 11)
        shortcutDescLabel.textColor = .secondaryLabelColor
        shortcutDescLabel.frame = NSRect(x: pad, y: y, width: w - pad * 2, height: 28)
        addSubview(shortcutDescLabel)

        y -= 12
        addDivider(atY: y, width: w - pad * 2, x: pad)

        // Checkboxes
        let checkboxes = [dockCheckbox, compactCheckbox, allScreensCheckbox, allSpacesCheckbox]
        for cb in checkboxes {
            y -= 25
            cb.target = self
            cb.action = #selector(handleCheckboxesChanged)
            cb.frame = NSRect(x: pad, y: y, width: w - pad * 2, height: 20)
            addSubview(cb)
        }

        y -= 14
        addDivider(atY: y, width: w - pad * 2, x: pad)

        // Footer
        y -= 30
        let versionLabel = NSTextField(labelWithString: "Phiên bản 1.0.0 (Pure AppKit)")
        versionLabel.font = NSFont.systemFont(ofSize: 11)
        versionLabel.textColor = .secondaryLabelColor
        versionLabel.frame = NSRect(x: pad, y: y + 4, width: 220, height: 16)
        addSubview(versionLabel)

        let quitBtn = NSButton(title: "Thoát CofTab", target: self, action: #selector(handleQuit))
        quitBtn.bezelStyle = .rounded
        quitBtn.contentTintColor = .systemRed
        quitBtn.frame = NSRect(x: w - pad - 110, y: y, width: 110, height: 26)
        addSubview(quitBtn)
    }

    private func addDivider(atY y: CGFloat, width: CGFloat, x: CGFloat) {
        let box = NSBox(frame: NSRect(x: x, y: y, width: width, height: 1))
        box.boxType = .separator
        addSubview(box)
    }

    public func refreshState() {
        let settings = AppSettings.shared
        let axTrusted = AccessibilityHelper.isProcessTrusted()
        let scTrusted = AccessibilityHelper.isScreenCaptureTrusted()

        axStatusDot.layer?.backgroundColor = (axTrusted ? NSColor.systemGreen : NSColor.systemOrange).cgColor
        axStatusLabel.stringValue = axTrusted ? "Đã được cấp quyền truy cập hệ thống" : "Chưa nhận diện quyền"

        screenStatusDot.layer?.backgroundColor = (scTrusted ? NSColor.systemGreen : NSColor.systemOrange).cgColor
        screenStatusLabel.stringValue = scTrusted ? "Đã cấp quyền chụp ảnh màn hình" : "Chưa cấp quyền (cần cho Live Thumbnail)"

        shortcutSegment.selectedSegment = (settings.shortcutMode == .commandTab) ? 0 : 1
        shortcutDescLabel.stringValue = (settings.shortcutMode == .commandTab)
            ? "CofTab thay thế trực tiếp bảng chuyển đổi mặc định của macOS khi bấm Command + Tab."
            : "Sử dụng Option + Tab để chuyển cửa sổ (giữ nguyên Command + Tab mặc định)."

        dockCheckbox.state = settings.showDockIcon ? .on : .off
        compactCheckbox.state = settings.isCompactMode ? .on : .off
        allScreensCheckbox.state = settings.showAllScreens ? .on : .off
        allSpacesCheckbox.state = settings.showAllSpaces ? .on : .off
    }

    @objc private func handleOpenAX() {
        AccessibilityHelper.requestAccessibilityPermission()
        AccessibilityHelper.openSystemAccessibilitySettings()
        refreshState()
    }

    @objc private func handleRelaunch() {
        AccessibilityHelper.relaunch()
    }

    @objc private func handleOpenScreenCapture() {
        AccessibilityHelper.requestScreenCapturePermission()
        AccessibilityHelper.openSystemScreenCaptureSettings()
        refreshState()
    }

    @objc private func handleShortcutChanged() {
        AppSettings.shared.shortcutMode = (shortcutSegment.selectedSegment == 0) ? .commandTab : .optionTab
        refreshState()
    }

    @objc private func handleCheckboxesChanged() {
        let settings = AppSettings.shared
        settings.showDockIcon = (dockCheckbox.state == .on)
        settings.isCompactMode = (compactCheckbox.state == .on)
        settings.showAllScreens = (allScreensCheckbox.state == .on)
        settings.showAllSpaces = (allSpacesCheckbox.state == .on)
    }

    @objc private func handleQuit() {
        NSApplication.shared.terminate(nil)
    }
}
