import AppKit

/// Main window content: general preferences and the active cleaners built from
/// native AppKit controls. No SwiftUI or navigation runtime is loaded for it.
final class MainWindowView: NSView {
    private let model: AppModel
    private var observerToken: UUID?
    private let dockSwitch = NSSwitch()
    private var cleanerSwitches: [CleanerID: NSSwitch] = [:]
    private let statusLabel = NSTextField(wrappingLabelWithString: "")

    init(model: AppModel) {
        self.model = model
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
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -16)
        ])

        addFullWidth(sectionLabel("General"), to: stack)
        addFullWidth(dockRow(), to: stack)
        addFullWidth(captionLabel("Cleaning controls live in the menu bar"), to: stack)
        addFullWidth(separator(), to: stack)

        addFullWidth(sectionLabel("Cleaners"), to: stack)
        for info in CleanerInfo.all {
            addFullWidth(cleanerRow(for: info), to: stack)
        }
        addFullWidth(clipboardRow(), to: stack)

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.maximumNumberOfLines = 2
        addFullWidth(statusLabel, to: stack)
    }

    private func addFullWidth(_ view: NSView, to stack: NSStackView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func sectionLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        return label
    }

    private func captionLabel(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        return label
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }

    private func symbolImage(_ name: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true
        return image
    }

    private func dockRow() -> NSView {
        let label = NSTextField(labelWithString: "Show icon in dock")
        label.font = .systemFont(ofSize: 13)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)

        dockSwitch.target = self
        dockSwitch.action = #selector(dockSwitchChanged(_:))

        let row = NSStackView(views: [label, dockSwitch])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    private func cleanerRow(for info: CleanerInfo) -> NSView {
        let icon = NSImageView()
        icon.image = symbolImage(info.symbol)
        icon.contentTintColor = .secondaryLabelColor
        icon.imageScaling = .scaleProportionallyDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18)
        ])

        let title = NSTextField(labelWithString: info.title)
        title.font = .systemFont(ofSize: 13)

        let blurb = NSTextField(labelWithString: info.blurb)
        blurb.font = .systemFont(ofSize: 11)
        blurb.textColor = .secondaryLabelColor
        blurb.lineBreakMode = .byTruncatingTail
        blurb.maximumNumberOfLines = 1

        let textStack = NSStackView(views: [title, blurb])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let toggle = NSSwitch()
        toggle.target = self
        toggle.action = #selector(cleanerSwitchChanged(_:))
        toggle.setContentHuggingPriority(.required, for: .horizontal)
        cleanerSwitches[info.id] = toggle

        let row = NSStackView(views: [icon, textStack, toggle])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    private func clipboardRow() -> NSView {
        let label = NSTextField(labelWithString: "Clipboard")
        label.font = .systemFont(ofSize: 13)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let button = NSButton(
            title: "Clean Clipboard",
            target: self,
            action: #selector(cleanNowClicked(_:))
        )
        button.bezelStyle = .rounded
        button.setContentHuggingPriority(.required, for: .horizontal)

        let row = NSStackView(views: [label, button])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    // MARK: Actions

    @objc private func dockSwitchChanged(_ sender: NSSwitch) {
        model.setShowDockIcon(sender.state == .on)
    }

    @objc private func cleanerSwitchChanged(_ sender: NSSwitch) {
        guard let id = cleanerSwitches.first(where: { $0.value === sender })?.key else { return }
        model.setCleanerEnabled(id, sender.state == .on)
    }

    @objc private func cleanNowClicked(_ sender: NSButton) {
        model.cleanNow()
    }

    // MARK: Refresh

    private func refresh() {
        dockSwitch.state = model.showDockIcon ? .on : .off
        dockSwitch.isEnabled = model.showDockCheckboxEnabled
        for (id, toggle) in cleanerSwitches {
            toggle.state = model.isCleanerEnabled(id) ? .on : .off
        }
        statusLabel.stringValue = statusText
    }

    private var statusText: String {
        if let status = model.manualStatus, !status.isEmpty {
            return status
        }
        if !model.autoClearEnabled {
            return "Automatic cleaning is off"
        }
        if let last = model.lastCleanedAt {
            let suffix = model.cleanedCount == 1 ? "clean" : "cleans"
            let time = DateFormatter.localizedString(from: last, dateStyle: .none, timeStyle: .short)
            return "Automatic cleaning is on · \(model.cleanedCount) \(suffix) this session · last \(time)"
        }
        return "Automatic cleaning is on · cleans within half a second"
    }
}
