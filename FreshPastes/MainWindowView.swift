import SwiftUI

// MARK: - Main window

/// Main window: general preferences and the active cleaners in one list.
struct MainWindowView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Show icon in dock", isOn: Binding(
                        get: { model.showDockIcon },
                        set: { model.setShowDockIcon($0) }
                    ))
                    .toggleStyle(.switch)
                    .disabled(!model.showDockCheckboxEnabled)
                } header: {
                    Text("General")
                } footer: {
                    Text("Cleaning controls live in the menu bar")
                        .foregroundStyle(.secondary)
                }

                Section {
                    ForEach(CleanerInfo.all) { info in
                        Toggle(isOn: Binding(
                            get: { model.isCleanerEnabled(info.id) },
                            set: { model.setCleanerEnabled(info.id, $0) }
                        )) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(info.title)
                                    Text(info.blurb)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: info.symbol)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                    }

                    LabeledContent("Clipboard") {
                        Button("Clean Clipboard") {
                            model.cleanNow()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } header: {
                    Text("Cleaners")
                } footer: {
                    Text(statusText)
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.inset)
            .navigationTitle(AppInfo.name)
        }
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
            return "Automatic cleaning is on · \(model.cleanedCount) \(suffix) this session · last \(last.formatted(date: .omitted, time: .shortened))"
        }
        return "Automatic cleaning is on · cleans within half a second"
    }
}
