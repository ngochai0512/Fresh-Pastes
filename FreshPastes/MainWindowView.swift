import SwiftUI

// MARK: - Main window

/// Main window: the preferences form built from native toggles and a link to Cleaners.
struct MainWindowView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("General") {
                Toggle("Show icon in dock", isOn: Binding(
                    get: { model.showDockIcon },
                    set: { model.setShowDockIcon($0) }
                ))
                .disabled(!model.showDockCheckboxEnabled)

                Button("Manage cleaners…") {
                    model.openCleaners()
                }
                .buttonStyle(.link)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
