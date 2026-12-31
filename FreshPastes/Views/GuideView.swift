import AppKit

/// Guide window content built from native AppKit controls.
final class GuideView: NSView {
    private let model: AppModel
    private let onOpenPreferences: () -> Void
    private var observerToken: UUID?
    private let autoCheckbox = NSButton(checkboxWithTitle: "Clean automatically when I copy", target: nil, action: nil)
    private let statusLabel = NSTextField(labelWithString: "")

    init(model: AppModel, onOpenPreferences: @escaping () -> Void) {
        self.model = model
        self.onOpenPreferences = onOpenPreferences
        super.init(frame: .zero)
        autoresizingMask = [.width, .height]
        buildLayout()
        observerToken = model.addObserver { [weak self] in self?.refresh() }
        refresh()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let observerToken {
            model.removeObserver(observerToken)
        }
    }

    // MARK: Layout

    private func buildLayout() {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let openButton = NSButton(
            title: "Open Preferences",
            target: self,
            action: #selector(openPreferencesClicked(_:))
        )
        openButton.bezelStyle = .rounded
        openButton.keyEquivalent = "\r"
        openButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(openButton)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 24),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: openButton.topAnchor, constant: -12),
            openButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            openButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -20)
        ])

        let title = NSTextField(labelWithString: AppInfo.name)
        title.font = .systemFont(ofSize: 28, weight: .regular)
        let subtitle = NSTextField(labelWithString: "Clean text, every time you copy")
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor

        let titleStack = NSStackView(views: [title, subtitle])
        titleStack.orientation = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 4
        addFullWidth(titleStack, to: stack)

        addFullWidth(separator(), to: stack)

        addFullWidth(featureRow(symbol: "doc.on.clipboard", text: "Copied rich text is flattened to clean plain text"), to: stack)
        addFullWidth(featureRow(symbol: "checkmark.shield", text: "Plain text and images are left alone"), to: stack)
        addFullWidth(featureRow(symbol: "lock", text: "Nothing you copy is stored, logged or sent anywhere"), to: stack)

        addFullWidth(separator(), to: stack)

        let cleanButton = NSButton(
            title: "Clean Clipboard",
            target: self,
            action: #selector(cleanNowClicked(_:))
        )
        cleanButton.bezelStyle = .rounded
        cleanButton.setContentHuggingPriority(.required, for: .horizontal)

        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let actionRow = NSStackView(views: [cleanButton, statusLabel])
        actionRow.orientation = .horizontal
        actionRow.alignment = .centerY
        actionRow.spacing = 12
        addFullWidth(actionRow, to: stack)

        autoCheckbox.target = self
        autoCheckbox.action = #selector(autoCheckboxChanged(_:))
        addFullWidth(autoCheckbox, to: stack)
    }

    private func addFullWidth(_ view: NSView, to stack: NSStackView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }

    private func featureRow(symbol: String, text: String) -> NSView {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true
        let icon = NSImageView()
        icon.image = image
        icon.contentTintColor = .secondaryLabelColor
        icon.imageScaling = .scaleProportionallyDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 20),
            icon.heightAnchor.constraint(equalToConstant: 20)
        ])

        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [icon, label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    // MARK: Actions

    @objc private func cleanNowClicked(_ sender: NSButton) {
        model.cleanNow()
    }

    @objc private func autoCheckboxChanged(_ sender: NSButton) {
        model.setAutoClear(sender.state == .on)
    }

    @objc private func openPreferencesClicked(_ sender: NSButton) {
        onOpenPreferences()
    }

    // MARK: Refresh

    private func refresh() {
        autoCheckbox.state = model.autoClearEnabled ? .on : .off
        statusLabel.stringValue = guideStatusText
    }

    private var guideStatusText: String {
        if let status = model.manualStatus, !status.isEmpty {
            return status
        }
        return "No history, no tracking"
    }
}
