import SwiftUI

// MARK: - Cleaners window

/// Cleaners window: the active cleaner's toggle and a manual clean action.
struct CleanersView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            statusLine
            Form {
                Section("Active cleaners") {
                    ForEach(CleanerInfo.all) { info in
                        Toggle(isOn: Binding(
                            get: { model.isCleanerEnabled(info.id) },
                            set: { model.setCleanerEnabled(info.id, $0) }
                        )) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(info.title)
                                    Text(info.blurb + " Images and plain text stay untouched.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: info.symbol)
                                    .foregroundStyle(.tint)
                            }
                        }
                        .toggleStyle(.switch)
                    }
                }
            }
            .formStyle(.grouped)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Cleaners")
                    .font(.largeTitle.bold())
                Text("Choose what Fresh Pastes removes when it cleans your clipboard.")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button("Clean Clipboard Now") {
                model.cleanNow()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var statusLine: some View {
        HStack(spacing: 8) {
            Label(statusText, systemImage: model.autoClearEnabled ? "checkmark.circle.fill" : "pause.circle.fill")
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let last = model.lastCleanedAt {
                Text("Last clean \(last, style: .time)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusText: String {
        if let status = model.manualStatus, !status.isEmpty {
            return status
        }
        if !model.autoClearEnabled {
            return "Automatic cleaning is off. Use Clean Clipboard Now or the menu."
        }
        if model.lastCleanedAt != nil {
            let suffix = model.cleanedCount == 1 ? "clean" : "cleans"
            return "Automatic cleaning is on · \(model.cleanedCount) \(suffix) this session"
        }
        return "Automatic cleaning is on. Copy rich text and it is cleaned within half a second."
    }
}
