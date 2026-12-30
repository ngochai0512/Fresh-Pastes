import SwiftUI

// MARK: - Guide window

/// Guide window: what Fresh Pastes does, its privacy behavior, and the two main controls.
struct GuideView: View {
    @ObservedObject var model: AppModel
    let onOpenPreferences: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(AppInfo.name)
                    .font(.largeTitle.bold())
                Text("Clean text, every time you copy.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                Label("Fresh Pastes watches your clipboard and turns copied rich text into clean plain text.", systemImage: "doc.on.clipboard")
                Label("Plain text and images are never changed.", systemImage: "checkmark.shield")
                Label("Nothing you copy is stored, logged or sent anywhere.", systemImage: "lock")
            }
            .font(.body)

            Divider()

            HStack(spacing: 12) {
                Button("Clean Clipboard") {
                    model.cleanNow()
                }
                .buttonStyle(.borderedProminent)

                Text(guideStatusText)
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
        return "Ready — no history, no tracking"
    }
}
