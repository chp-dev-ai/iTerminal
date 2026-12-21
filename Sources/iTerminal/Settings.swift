import AppKit
import SwiftTerm

final class SettingsWindowController: NSWindowController {
    var onFontSizeChange: (() -> Void)?

    private let skins: [Skin] = [.system, .light, .dark]
    private lazy var appearanceControl = NSSegmentedControl(
        labels: [L10n.text("Automatic"), L10n.text("Light"), L10n.text("Dark")],
        trackingMode: .selectOne,
        target: self,
        action: #selector(appearanceChanged(_:))
    )

    private lazy var languageControl = NSSegmentedControl(
        labels: [L10n.text("Automatic"), L10n.text("Simplified Chinese"), L10n.text("English")],
        trackingMode: .selectOne,
        target: self,
        action: #selector(languageChanged(_:))
    )
    private let languageHint = label(L10n.text("Restart iTerminal to apply language changes."), size: 11, color: .secondaryLabelColor)

    private let appThemePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let themePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let previewBox = NSView()
    private let previewText = NSTextField(labelWithString: "dev@server ~ % ssh prod|")
    private var previewDots: [NSView] = []

    private let slider = NSSlider()
    private let stepper = NSStepper()
    private let valueLabel = label("", size: 13, weight: .medium)
    private lazy var resetButton = button(L10n.text("Reset"), target: self, action: #selector(resetFontSize))

    private lazy var cursorControl = NSSegmentedControl(
        labels: [L10n.text("Block"), L10n.text("Underline"), L10n.text("Bar")],
        trackingMode: .selectOne,
        target: self,
        action: #selector(cursorChanged)
    )
    private lazy var blinkCheckbox = NSButton(checkboxWithTitle: L10n.text("Blink"), target: self, action: #selector(cursorChanged))

    private let bellSwitch = NSSwitch()
    private lazy var doneButton = button(L10n.text("Done"), target: self, action: #selector(closeSettings))

    private let launchLanguage = AppLanguage.selected

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 428),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.text("Settings")
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        setupUI()
        syncAllControls()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func present() {
        syncAllControls()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        appThemePopup.addItems(withTitles: AppTheme.allCases.map(\.title))
        appThemePopup.target = self
        appThemePopup.action = #selector(appThemeChanged(_:))

        themePopup.addItems(withTitles: TerminalTheme.allCases.map(\.title))
        themePopup.target = self
        themePopup.action = #selector(themeChanged(_:))

        previewBox.wantsLayer = true
        previewBox.layer?.cornerRadius = 8
        previewBox.layer?.borderWidth = 1
        previewText.font = TerminalFontSize.font
        previewText.lineBreakMode = .byTruncatingTail
        previewDots = (0..<6).map { _ in
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 5
            dot.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 10),
                dot.heightAnchor.constraint(equalToConstant: 10)
            ])
            return dot
        }
        let dotsRow = horizontal(previewDots, spacing: 6)
        let previewSpacer = NSView()
        previewSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let previewRow = horizontal([previewText, previewSpacer, dotsRow], spacing: 8)
        pin(previewRow, in: previewBox, inset: 10)

        slider.minValue = Double(TerminalFontSize.range.lowerBound)
        slider.maxValue = Double(TerminalFontSize.range.upperBound)
        slider.numberOfTickMarks = TerminalFontSize.range.count
        slider.allowsTickMarkValuesOnly = true
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(sliderChanged(_:))
        slider.widthAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true

        stepper.minValue = Double(TerminalFontSize.range.lowerBound)
        stepper.maxValue = Double(TerminalFontSize.range.upperBound)
        stepper.increment = 1
        stepper.valueWraps = false
        stepper.target = self
        stepper.action = #selector(stepperChanged(_:))

        valueLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        valueLabel.alignment = .right
        valueLabel.widthAnchor.constraint(equalToConstant: 46).isActive = true

        let fontControls = horizontal([slider, valueLabel, stepper, resetButton], spacing: 8)
        let cursorRow = horizontal([cursorControl, blinkCheckbox], spacing: 12)

        bellSwitch.target = self
        bellSwitch.action = #selector(bellChanged(_:))
        let bellHint = label(L10n.text("Play an alert sound when the terminal rings the bell."), size: 12, color: .secondaryLabelColor)
        let bellRow = horizontal([bellSwitch, bellHint], spacing: 10)

        let themeStack = vertical([themePopup, previewBox], spacing: 8)
        themePopup.widthAnchor.constraint(equalTo: themeStack.widthAnchor).isActive = true
        previewBox.widthAnchor.constraint(equalTo: themeStack.widthAnchor).isActive = true

        let languageStack = vertical([languageControl, languageHint], spacing: 4)

        let rows: [(String, NSView)] = [
            (L10n.text("Appearance"), appearanceControl),
            (L10n.text("App Theme"), appThemePopup),
            (L10n.text("Language"), languageStack),
            (L10n.text("Terminal Theme"), themeStack),
            (L10n.text("Default Font Size"), fontControls),
            (L10n.text("Cursor Style"), cursorRow),
            (L10n.text("Bell"), bellRow)
        ]

        let grid = NSGridView(views: rows.map { title, control in
            let titleField = label(title, size: 13, weight: .regular)
            titleField.alignment = .right
            titleField.setContentHuggingPriority(.required, for: .horizontal)
            return [titleField, control]
        })
        grid.columnSpacing = 14
        grid.rowSpacing = 14
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .fill
        grid.row(at: 2).yPlacement = .top
        grid.row(at: 3).yPlacement = .top

        doneButton.bezelColor = .controlAccentColor
        doneButton.keyEquivalent = "\r"
        let footerSpacer = NSView()
        footerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let footer = horizontal([footerSpacer, doneButton], spacing: 8)

        let root = vertical([grid, footer], spacing: 18)
        pin(root, in: contentView, inset: 20)
        grid.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        footer.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
    }

    @objc private func appearanceChanged(_ sender: NSSegmentedControl) {
        guard skins.indices.contains(sender.selectedSegment) else { return }
        Skin.selected = skins[sender.selectedSegment]
        window?.appearance = Skin.selected.appearance
        updateThemePreview()
        onFontSizeChange?()
    }

    @objc private func languageChanged(_ sender: NSSegmentedControl) {
        let languages = AppLanguage.allCases
        guard languages.indices.contains(sender.selectedSegment) else { return }
        AppLanguage.selected = languages[sender.selectedSegment]
        languageHint.isHidden = AppLanguage.selected == launchLanguage
    }

    @objc private func appThemeChanged(_ sender: NSPopUpButton) {
        let index = max(0, sender.indexOfSelectedItem)
        guard AppTheme.allCases.indices.contains(index) else { return }
        AppTheme.selected = AppTheme.allCases[index]
        onFontSizeChange?()
    }

    @objc private func themeChanged(_ sender: NSPopUpButton) {
        let index = max(0, sender.indexOfSelectedItem)
        guard TerminalTheme.allCases.indices.contains(index) else { return }
        TerminalTheme.selected = TerminalTheme.allCases[index]
        updateThemePreview()
        onFontSizeChange?()
    }

    @objc private func sliderChanged(_ sender: NSSlider) {
        applyFontSize(Int(sender.doubleValue.rounded()))
    }

    @objc private func stepperChanged(_ sender: NSStepper) {
        applyFontSize(sender.integerValue)
    }

    @objc private func resetFontSize() {
        applyFontSize(TerminalFontSize.defaultSize)
    }

    @objc private func cursorChanged() {
        let blink = blinkCheckbox.state == .on
        let style: CursorStyle
        switch cursorControl.selectedSegment {
        case 0: style = blink ? .blinkBlock : .steadyBlock
        case 1: style = blink ? .blinkUnderline : .steadyUnderline
        default: style = blink ? .blinkBar : .steadyBar
        }
        TerminalCursorPreference.selected = style
        onFontSizeChange?()
    }

    @objc private func bellChanged(_ sender: NSSwitch) {
        TerminalBellPreference.enabled = sender.state == .on
        onFontSizeChange?()
    }

    @objc private func closeSettings() {
        window?.close()
    }

    private func applyFontSize(_ size: Int) {
        let clamped = TerminalFontSize.clamp(size)
        let changed = TerminalFontSize.selected != clamped
        TerminalFontSize.selected = clamped
        syncFontSizeControls(clamped)
        updateThemePreview()
        if changed {
            onFontSizeChange?()
        }
    }

    private func syncAllControls() {
        window?.appearance = Skin.selected.appearance
        appearanceControl.selectedSegment = skins.firstIndex(of: Skin.selected) ?? 0
        languageControl.selectedSegment = AppLanguage.allCases.firstIndex(of: AppLanguage.selected) ?? 0
        languageHint.isHidden = AppLanguage.selected == launchLanguage
        appThemePopup.selectItem(at: AppTheme.allCases.firstIndex(of: AppTheme.selected) ?? 0)
        themePopup.selectItem(at: TerminalTheme.allCases.firstIndex(of: TerminalTheme.selected) ?? 0)
        syncFontSizeControls(TerminalFontSize.selected)

        switch TerminalCursorPreference.selected {
        case .blinkBlock:
            cursorControl.selectedSegment = 0
            blinkCheckbox.state = .on
        case .steadyBlock:
            cursorControl.selectedSegment = 0
            blinkCheckbox.state = .off
        case .blinkUnderline:
            cursorControl.selectedSegment = 1
            blinkCheckbox.state = .on
        case .steadyUnderline:
            cursorControl.selectedSegment = 1
            blinkCheckbox.state = .off
        case .blinkBar:
            cursorControl.selectedSegment = 2
            blinkCheckbox.state = .on
        case .steadyBar:
            cursorControl.selectedSegment = 2
            blinkCheckbox.state = .off
        }

        bellSwitch.state = TerminalBellPreference.enabled ? .on : .off
        updateThemePreview()
    }

    private func syncFontSizeControls(_ size: Int) {
        slider.integerValue = size
        stepper.integerValue = size
        valueLabel.stringValue = L10n.format("%lld pt", size)
        resetButton.isEnabled = size != TerminalFontSize.defaultSize
    }

    private func updateThemePreview() {
        let dark: Bool
        switch Skin.selected {
        case .dark: dark = true
        case .light: dark = false
        case .system:
            dark = (window?.effectiveAppearance ?? NSApp.effectiveAppearance).bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
        let theme = TerminalTheme.selected
        let colors = theme.colors(dark: dark)
        previewBox.layer?.backgroundColor = colors.background.cgColor
        previewBox.layer?.borderColor = colors.foreground.withAlphaComponent(0.18).cgColor
        previewText.textColor = colors.foreground
        previewText.font = .monospacedSystemFont(ofSize: CGFloat(min(TerminalFontSize.selected, 16)), weight: .regular)
        for (dot, color) in zip(previewDots, theme.paletteDots) {
            dot.layer?.backgroundColor = color.cgColor
        }
    }
}
