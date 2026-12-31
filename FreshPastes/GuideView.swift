import SwiftUI

// MARK: - Guide window

/// Guide window: what Fresh Pastes does, its privacy behavior, and the two main controls.
struct GuideView: View {
    @ObservedObject var model: AppModel
    let onOpenPreferences: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text(AppInfo.name)
                    .font(.title)
                Text("Clean text, every time you copy")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            Divider()

            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 12) {
                GridRow {
                    Image(systemName: "doc.on.clipboard")
                        .foregroundStyle(.secondary)
                        .frame(width: 20, alignment: .center)
                    Text("Copied rich text is flattened to clean plain text")
                }
                GridRow {
                    Image(systemName: "checkmark.shield")
                        .foregroundStyle(.secondary)
                        .frame(width: 20, alignment: .center)
                    Text("Plain text and images are left alone")
                }
                GridRow {
                    Image(systemName: "lock")
                        .foregroundStyle(.secondary)
                        .frame(width: 20, alignment: .center)
                    Text("Nothing you copy is stored, logged or sent anywhere")
                }
            }

            Divider()

            HStack(spacing: 12) {
                Button("Clean Clipboard") {
                    model.cleanNow()
                }
                .buttonStyle(.borderedProminent)

                Text(guideStatusText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }

            Toggle("Clean automatically when I copy", isOn: Binding(
                get: { model.autoClearEnabled },
                set: { model.setAutoClear($0) }
            ))
            .toggleStyle(.checkbox)

            Spacer(minLength: 0)

            HStack {
                Spacer(minLength: 0)
                Button("Open Preferences") {
                    onOpenPreferences()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var guideStatusText: String {
        if let status = model.manualStatus, !status.isEmpty {
            return status
        }
        return "No history, no tracking"
    }
}
