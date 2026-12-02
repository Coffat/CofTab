import AppKit
import QuartzCore

@MainActor
public final class SwitcherView: NSView {
    private unowned let state: SwitcherState

    private let carouselContainer = NSView()
    private let bottomBar = NSView()
    private let counterLabel = NSTextField(labelWithString: "")

    private var activeCards: [CGWindowID: CarouselCardView] = [:]
    private var compactPills: [CGWindowID: CompactPillView] = [:]

    public init(frame frameRect: NSRect, state: SwitcherState) {
        self.state = state
        super.init(frame: frameRect)
        self.wantsLayer = true
        setupSubviews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupSubviews() {
        carouselContainer.wantsLayer = true
        carouselContainer.layer?.masksToBounds = false
        addSubview(carouselContainer)

        bottomBar.wantsLayer = true
        addSubview(bottomBar)

        let shortcuts: [(String, String)] = [
            ("↵", "Chọn"),
            ("⇥", "Tiếp"),
            ("⇧⇥", "Trước"),
            ("← →", "Lướt"),
            ("W", "Đóng"),
            ("M", "Thu nhỏ"),
            ("⎋", "Thoát")
        ]

        var currentX: CGFloat = 24
        for (key, label) in shortcuts {
            let badge = createShortcutBadge(key: key, label: label)
            badge.frame.origin = NSPoint(x: currentX, y: 6)
            bottomBar.addSubview(badge)
            currentX += badge.frame.width + 10
        }

        counterLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        counterLabel.textColor = NSColor.white.withAlphaComponent(0.72)
        counterLabel.alignment = .right
        bottomBar.addSubview(counterLabel)
    }

    private func createShortcutBadge(key: String, label: String) -> NSView {
        let container = NSView()
        container.wantsLayer = true

        let keyBox = NSView()
        keyBox.wantsLayer = true
        keyBox.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
        keyBox.layer?.cornerRadius = 4
        keyBox.layer?.cornerCurve = .continuous

        let keyField = NSTextField(labelWithString: key)
        keyField.font = NSFont.systemFont(ofSize: 10, weight: .bold)
        keyField.textColor = .white
        keyField.sizeToFit()

        let keyW = max(18, keyField.frame.width + 10)
        let keyH: CGFloat = 18
        keyBox.frame = NSRect(x: 0, y: 0, width: keyW, height: keyH)
        keyField.frame = NSRect(
            x: round((keyW - keyField.frame.width) / 2),
            y: round((keyH - keyField.frame.height) / 2),
            width: keyField.frame.width,
            height: keyField.frame.height
        )
        keyBox.addSubview(keyField)
        container.addSubview(keyBox)

        let descField = NSTextField(labelWithString: label)
        descField.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        descField.textColor = NSColor.white.withAlphaComponent(0.72)
        descField.sizeToFit()
        descField.frame = NSRect(
            x: keyW + 4,
            y: round((keyH - descField.frame.height) / 2),
            width: descField.frame.width,
            height: descField.frame.height
        )
        container.addSubview(descField)

        container.frame = NSRect(x: 0, y: 0, width: keyW + 4 + descField.frame.width, height: keyH)
        return container
    }

    public override func layout() {
        super.layout()
        bottomBar.frame = NSRect(x: 0, y: 12, width: bounds.width, height: 30)
        counterLabel.frame = NSRect(x: bounds.width - 160, y: 6, width: 136, height: 18)
        carouselContainer.frame = NSRect(x: 0, y: 44, width: bounds.width, height: bounds.height - 54)
        layoutCards(animated: false)
    }

    public func clearCards() {
        for (_, v) in activeCards {
            v.removeFromSuperview()
        }
        activeCards.removeAll()
        for (_, v) in compactPills {
            v.removeFromSuperview()
        }
        compactPills.removeAll()
    }

    public func reloadData(animated: Bool) {
        updateCounter()
        layoutCards(animated: animated)
    }

    public func updateSelection(animated: Bool) {
        updateCounter()
        layoutCards(animated: animated)
    }

    public func updateThumbnail(for id: CGWindowID, image: NSImage) {
        if let card = activeCards[id] {
            card.updateThumbnail(image)
        }
    }

    private func updateCounter() {
        let count = state.windows.count
        if count > 0 {
            counterLabel.stringValue = "\(state.selectedIndex + 1) / \(count) cửa sổ"
        } else {
            counterLabel.stringValue = ""
        }
    }

    private func layoutCards(animated: Bool) {
        if state.isCompact {
            for (_, v) in activeCards { v.removeFromSuperview() }
            activeCards.removeAll()
            layoutCompactStrip(animated: animated)
            return
        }

        for (_, v) in compactPills { v.removeFromSuperview() }
        compactPills.removeAll()

        let windows = state.windows
        let selectedIndex = state.selectedIndex
        let containerW = carouselContainer.bounds.width > 0 ? carouselContainer.bounds.width : 820
        let containerH = carouselContainer.bounds.height > 0 ? carouselContainer.bounds.height : 286
        let centerX = containerW / 2.0
        let centerY = containerH / 2.0
        let cardStep: CGFloat = 280.0

        var visibleIDs = Set<CGWindowID>()

        for (index, win) in windows.enumerated() {
            let distance = abs(index - selectedIndex)
            guard distance <= 3 else { continue }
            visibleIDs.insert(win.id)

            let isSelected = (index == selectedIndex)
            let offsetIndex = CGFloat(index - selectedIndex)

            let cardW: CGFloat = isSelected ? 312 : 224
            let cardH: CGFloat = isSelected ? 204 : 146
            let cardCenterX = centerX + offsetIndex * cardStep
            let targetFrame = NSRect(
                x: round(cardCenterX - cardW / 2.0),
                y: round(centerY - cardH / 2.0),
                width: cardW,
                height: cardH
            )

            let targetAlpha: CGFloat
            switch distance {
            case 0: targetAlpha = 1.0
            case 1: targetAlpha = 0.72
            case 2: targetAlpha = 0.35
            default: targetAlpha = 0.0
            }

            let zPos = CGFloat(10 - distance)

            if let existingCard = activeCards[win.id] {
                existingCard.configure(
                    window: win,
                    isSelected: isSelected,
                    onSelect: { [weak self] in self?.state.onSelect?(win) },
                    onClose: { [weak self] in self?.state.onClose?(win) },
                    onMinimize: { [weak self] in self?.state.onMinimize?(win) }
                )
                existingCard.layer?.zPosition = zPos

                if animated {
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.16
                        ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                        existingCard.animator().frame = targetFrame
                        existingCard.animator().alphaValue = targetAlpha
                    }
                } else {
                    existingCard.frame = targetFrame
                    existingCard.alphaValue = targetAlpha
                }
            } else {
                let card = CarouselCardView(frame: targetFrame)
                card.configure(
                    window: win,
                    isSelected: isSelected,
                    onSelect: { [weak self] in self?.state.onSelect?(win) },
                    onClose: { [weak self] in self?.state.onClose?(win) },
                    onMinimize: { [weak self] in self?.state.onMinimize?(win) }
                )
                card.alphaValue = targetAlpha
                card.layer?.zPosition = zPos
                carouselContainer.addSubview(card)
                activeCards[win.id] = card
            }
        }

        // Remove cards outside visible range
        let staleIDs = activeCards.keys.filter { !visibleIDs.contains($0) }
        for id in staleIDs {
            activeCards[id]?.removeFromSuperview()
            activeCards.removeValue(forKey: id)
        }
    }

    private func layoutCompactStrip(animated: Bool) {
        let windows = state.windows
        let selectedIndex = state.selectedIndex
        let containerW = carouselContainer.bounds.width > 0 ? carouselContainer.bounds.width : 820
        let containerH = carouselContainer.bounds.height > 0 ? carouselContainer.bounds.height : 76
        let centerX = containerW / 2.0
        let centerY = containerH / 2.0
        let pillW: CGFloat = 200
        let pillH: CGFloat = 46
        let step: CGFloat = 210

        var visibleIDs = Set<CGWindowID>()

        for (index, win) in windows.enumerated() {
            let distance = abs(index - selectedIndex)
            guard distance <= 3 else { continue }
            visibleIDs.insert(win.id)

            let isSelected = (index == selectedIndex)
            let offsetIndex = CGFloat(index - selectedIndex)
            let targetFrame = NSRect(
                x: round(centerX + offsetIndex * step - pillW / 2.0),
                y: round(centerY - pillH / 2.0),
                width: pillW,
                height: pillH
            )
            let targetAlpha: CGFloat = isSelected ? 1.0 : (distance == 1 ? 0.78 : 0.45)

            if let pill = compactPills[win.id] {
                pill.configure(
                    window: win,
                    isSelected: isSelected,
                    onSelect: { [weak self] in self?.state.onSelect?(win) },
                    onClose: { [weak self] in self?.state.onClose?(win) }
                )
                if animated {
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.14
                        ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                        pill.animator().frame = targetFrame
                        pill.animator().alphaValue = targetAlpha
                    }
                } else {
                    pill.frame = targetFrame
                    pill.alphaValue = targetAlpha
                }
            } else {
                let pill = CompactPillView(frame: targetFrame)
                pill.configure(
                    window: win,
                    isSelected: isSelected,
                    onSelect: { [weak self] in self?.state.onSelect?(win) },
                    onClose: { [weak self] in self?.state.onClose?(win) }
                )
                pill.alphaValue = targetAlpha
                carouselContainer.addSubview(pill)
                compactPills[win.id] = pill
            }
        }

        let stale = compactPills.keys.filter { !visibleIDs.contains($0) }
        for id in stale {
            compactPills[id]?.removeFromSuperview()
            compactPills.removeValue(forKey: id)
        }
    }
}

// MARK: - Pure AppKit Carousel Card View
@MainActor
final class CarouselCardView: NSView {
    private let iconView = NSImageView()
    private let appNameLabel = NSTextField(labelWithString: "")
    private let statusBadge = NSTextField(labelWithString: "")
    private let minimizeBtn = NSButton()
    private let closeBtn = NSButton()

    private let letterboxView = NSView()
    private let thumbnailImageView = NSImageView()
    private let fallbackIconView = NSImageView()
    private let fallbackNameLabel = NSTextField(labelWithString: "")
    private let titleLabel = NSTextField(labelWithString: "")

    private var onSelectAction: (() -> Void)?
    private var onCloseAction: (() -> Void)?
    private var onMinimizeAction: (() -> Void)?
    private var isSelectedCard = false
    private var isHovered = false
    private var trackingArea: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.cornerCurve = .continuous
        setupUI()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        iconView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(iconView)

        appNameLabel.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        appNameLabel.textColor = .white
        appNameLabel.lineBreakMode = .byTruncatingTail
        appNameLabel.maximumNumberOfLines = 1
        addSubview(appNameLabel)

        statusBadge.font = NSFont.systemFont(ofSize: 9, weight: .semibold)
        statusBadge.textColor = .systemYellow
        statusBadge.wantsLayer = true
        statusBadge.layer?.backgroundColor = NSColor.systemYellow.withAlphaComponent(0.18).cgColor
        statusBadge.layer?.cornerRadius = 4
        statusBadge.alignment = .center
        statusBadge.isHidden = true
        addSubview(statusBadge)

        configureActionCircleButton(minimizeBtn, title: "−", color: NSColor.systemYellow.withAlphaComponent(0.88), action: #selector(handleMinimizeClick))
        configureActionCircleButton(closeBtn, title: "×", color: NSColor.systemRed.withAlphaComponent(0.88), action: #selector(handleCloseClick))
        addSubview(minimizeBtn)
        addSubview(closeBtn)

        letterboxView.wantsLayer = true
        letterboxView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.24).cgColor
        letterboxView.layer?.cornerRadius = 9
        letterboxView.layer?.cornerCurve = .continuous
        letterboxView.layer?.masksToBounds = true
        addSubview(letterboxView)

        thumbnailImageView.imageScaling = .scaleProportionallyUpOrDown
        thumbnailImageView.imageAlignment = .alignCenter
        letterboxView.addSubview(thumbnailImageView)

        fallbackIconView.imageScaling = .scaleProportionallyUpOrDown
        letterboxView.addSubview(fallbackIconView)

        fallbackNameLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        fallbackNameLabel.textColor = NSColor.white.withAlphaComponent(0.75)
        fallbackNameLabel.alignment = .center
        fallbackNameLabel.lineBreakMode = .byTruncatingTail
        letterboxView.addSubview(fallbackNameLabel)

        titleLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        titleLabel.textColor = .white
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        addSubview(titleLabel)
    }

    private func configureActionCircleButton(_ button: NSButton, title: String, color: NSColor, action: Selector) {
        button.title = title
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.backgroundColor = color.cgColor
        button.layer?.cornerRadius = 7.5
        button.font = NSFont.systemFont(ofSize: 10, weight: .bold)
        button.contentTintColor = .white
        button.target = self
        button.action = action
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateAppearance()
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if !closeBtn.isHidden && closeBtn.frame.contains(pt) {
            return
        }
        if !minimizeBtn.isHidden && minimizeBtn.frame.contains(pt) {
            return
        }
        onSelectAction?()
    }

    @objc private func handleCloseClick() {
        onCloseAction?()
    }

    @objc private func handleMinimizeClick() {
        onMinimizeAction?()
    }

    func configure(
        window: WindowItem,
        isSelected: Bool,
        onSelect: @escaping () -> Void,
        onClose: @escaping () -> Void,
        onMinimize: @escaping () -> Void
    ) {
        self.isSelectedCard = isSelected
        self.onSelectAction = onSelect
        self.onCloseAction = onClose
        self.onMinimizeAction = onMinimize

        iconView.image = window.appIcon
        appNameLabel.stringValue = window.appName

        if window.isMinimized {
            statusBadge.stringValue = "Thu nhỏ"
            statusBadge.isHidden = false
        } else if window.isHidden {
            statusBadge.stringValue = "Ẩn"
            statusBadge.isHidden = false
        } else {
            statusBadge.isHidden = true
        }

        if let thumb = window.thumbnail, !window.isMinimized {
            thumbnailImageView.image = thumb
            thumbnailImageView.isHidden = false
            fallbackIconView.isHidden = true
            fallbackNameLabel.isHidden = true
        } else {
            thumbnailImageView.image = nil
            thumbnailImageView.isHidden = true
            fallbackIconView.image = window.appIcon
            fallbackIconView.isHidden = false
            fallbackNameLabel.stringValue = window.appName
            fallbackNameLabel.isHidden = false
        }

        titleLabel.stringValue = window.title.isEmpty ? window.appName : window.title
        titleLabel.font = NSFont.systemFont(ofSize: isSelected ? 12 : 11, weight: isSelected ? .semibold : .medium)
        titleLabel.textColor = isSelected ? .white : NSColor.white.withAlphaComponent(0.75)

        updateAppearance()
        needsLayout = true
    }

    func updateThumbnail(_ image: NSImage) {
        thumbnailImageView.image = image
        thumbnailImageView.isHidden = false
        fallbackIconView.isHidden = true
        fallbackNameLabel.isHidden = true
    }

    private func updateAppearance() {
        let showActions = isSelectedCard || isHovered
        minimizeBtn.isHidden = !showActions
        closeBtn.isHidden = !showActions

        if isSelectedCard {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.20).cgColor
            layer?.borderColor = NSColor.controlAccentColor.cgColor
            layer?.borderWidth = 2.0
            layer?.shadowColor = NSColor.controlAccentColor.cgColor
            layer?.shadowOpacity = 0.42
            layer?.shadowRadius = 14
            layer?.shadowOffset = CGSize(width: 0, height: -4)
        } else {
            let alpha: CGFloat = isHovered ? 0.10 : 0.06
            layer?.backgroundColor = NSColor.white.withAlphaComponent(alpha).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
            layer?.borderWidth = 1.0
            layer?.shadowOpacity = 0.0
        }
    }

    override func layout() {
        super.layout()
        let pad: CGFloat = 10
        let w = bounds.width
        let h = bounds.height

        let headerY = h - pad - 18
        iconView.frame = NSRect(x: pad, y: headerY, width: 18, height: 18)

        let actionWidth: CGFloat = (!closeBtn.isHidden) ? 38 : 0
        closeBtn.frame = NSRect(x: w - pad - 15, y: headerY + 1.5, width: 15, height: 15)
        minimizeBtn.frame = NSRect(x: w - pad - 34, y: headerY + 1.5, width: 15, height: 15)

        var badgeW: CGFloat = 0
        if !statusBadge.isHidden {
            statusBadge.sizeToFit()
            badgeW = statusBadge.frame.width + 8
            statusBadge.frame = NSRect(
                x: w - pad - actionWidth - badgeW - 4,
                y: headerY + 2,
                width: badgeW,
                height: 14
            )
        }

        let nameX = pad + 24
        let nameMaxW = max(40, w - nameX - pad - actionWidth - badgeW - 8)
        appNameLabel.frame = NSRect(x: nameX, y: headerY + 1, width: nameMaxW, height: 16)

        titleLabel.frame = NSRect(x: pad, y: pad - 1, width: w - pad * 2, height: 16)

        let letterboxY = pad + 20
        let letterboxH = max(40, headerY - letterboxY - 6)
        letterboxView.frame = NSRect(x: pad, y: letterboxY, width: w - pad * 2, height: letterboxH)

        let lbBounds = letterboxView.bounds
        thumbnailImageView.frame = lbBounds.insetBy(dx: 4, dy: 4)

        let iconDim: CGFloat = 40
        fallbackIconView.frame = NSRect(
            x: round((lbBounds.width - iconDim) / 2),
            y: round((lbBounds.height - iconDim) / 2 + 8),
            width: iconDim,
            height: iconDim
        )
        fallbackNameLabel.frame = NSRect(
            x: 8,
            y: max(4, round((lbBounds.height - iconDim) / 2 - 14)),
            width: lbBounds.width - 16,
            height: 16
        )
    }
}

// MARK: - Compact Pill View
@MainActor
final class CompactPillView: NSView {
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let appLabel = NSTextField(labelWithString: "")
    private var onSelectAction: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous

        iconView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(iconView)

        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.lineBreakMode = .byTruncatingTail
        addSubview(titleLabel)

        appLabel.font = NSFont.systemFont(ofSize: 10, weight: .regular)
        appLabel.textColor = NSColor.white.withAlphaComponent(0.6)
        appLabel.lineBreakMode = .byTruncatingTail
        addSubview(appLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        window: WindowItem,
        isSelected: Bool,
        onSelect: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.onSelectAction = onSelect
        iconView.image = window.appIcon
        titleLabel.stringValue = window.title.isEmpty ? window.appName : window.title
        appLabel.stringValue = window.appName

        if isSelected {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.26).cgColor
            layer?.borderColor = NSColor.controlAccentColor.cgColor
            layer?.borderWidth = 1.5
        } else {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
            layer?.borderWidth = 1.0
        }
        needsLayout = true
    }

    override func mouseDown(with event: NSEvent) {
        onSelectAction?()
    }

    override func layout() {
        super.layout()
        iconView.frame = NSRect(x: 10, y: round((bounds.height - 24) / 2), width: 24, height: 24)
        titleLabel.frame = NSRect(x: 42, y: bounds.height - 22, width: bounds.width - 52, height: 15)
        appLabel.frame = NSRect(x: 42, y: 7, width: bounds.width - 52, height: 13)
    }
}
