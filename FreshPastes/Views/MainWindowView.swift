import AppKit

/// Main window content: general preferences and the active cleaners built from
/// native AppKit controls laid out in one aligned settings column.
final class MainWindowView: NSView {
    private let model: AppModel
    private var observerToken: UUID?
    private let autoClearSwitch = NSSwitch()
    private let dockSwitch = NSSwitch()
    private var cleanerSwitches: [CleanerID: NSSwitch] = [:]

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
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 18),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -18)
        ])

        addFullWidth(sectionLabel("General"), to: stack)

        autoClearSwitch.target = self
        autoClearSwitch.action = #selector(autoClearSwitchChanged(_:))
        autoClearSwitch.setAccessibilityLabel("Automatically clear")
        addFullWidth(
            makeRow(title: "Automatically clear", subtitle: "Clean clipboard text as soon as it is copied", trailing: autoClearSwitch),
            to: stack
        )

        dockSwitch.target = self
        dockSwitch.action = #selector(dockSwitchChanged(_:))
        dockSwitch.setAccessibilityLabel("Show icon in dock")
        addFullWidth(makeRow(title: "Show icon in dock", subtitle: nil, trailing: dockSwitch), to: stack, spacingAfter: 20)

        addFullWidth(sectionLabel("Cleaners"), to: stack)

        for info in CleanerInfo.all {
            let toggle = NSSwitch()
            toggle.target = self
            toggle.action = #selector(cleanerSwitchChanged(_:))
            toggle.setAccessibilityLabel(info.title)
            cleanerSwitches[info.id] = toggle
            addFullWidth(makeRow(title: info.title, subtitle: info.blurb, trailing: toggle), to: stack)
        }

        let cleanButton = NSButton(
            title: "Clean Clipboard",
            target: self,
            action: #selector(cleanNowClicked(_:))
        )
        cleanButton.bezelStyle = .rounded
        cleanButton.controlSize = .large
        addFullWidth(makeRow(title: "Clipboard", subtitle: nil, trailing: cleanButton), to: stack)
    }

    private func addFullWidth(_ view: NSView, to stack: NSStackView, spacingAfter: CGFloat? = nil) {
        view.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        if let spacingAfter {
            stack.setCustomSpacing(spacingAfter, after: view)
        }
    }

    /// One aligned settings row: title and muted subtitle on the left, and a
    /// trailing control pinned to the right edge.
    private func makeRow(title: String, subtitle: String?, trailing: NSView) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(titleLabel)

        if let subtitle {
            let subtitleLabel = NSTextField(labelWithString: subtitle)
            subtitleLabel.font = .systemFont(ofSize: 11)
            subtitleLabel.textColor = .secondaryLabelColor
            subtitleLabel.lineBreakMode = .byTruncatingTail
            subtitleLabel.maximumNumberOfLines = 1
            subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            textStack.addArrangedSubview(subtitleLabel)
        }

        row.addSubview(textStack)
        trailing.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(trailing)

        NSLayoutConstraint.activate([
            textStack.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            textStack.trailingAnchor.constraint(equalTo: trailing.leadingAnchor, constant: -12),
            textStack.topAnchor.constraint(equalTo: row.topAnchor, constant: subtitle == nil ? 5 : 6),
            row.bottomAnchor.constraint(equalTo: textStack.bottomAnchor, constant: subtitle == nil ? 5 : 6),
            trailing.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            trailing.centerYAnchor.constraint(equalTo: row.centerYAnchor)
        ])
        return row
    }

    private func sectionLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        return label
    }

    // MARK: Actions

    @objc private func autoClearSwitchChanged(_ sender: NSSwitch) {
        model.setAutoClear(sender.state == .on)
    }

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
        autoClearSwitch.state = model.autoClearEnabled ? .on : .off
        dockSwitch.state = model.showDockIcon ? .on : .off
        dockSwitch.isEnabled = model.showDockCheckboxEnabled
        for (id, toggle) in cleanerSwitches {
            toggle.state = model.isCleanerEnabled(id) ? .on : .off
        }
    }
}
