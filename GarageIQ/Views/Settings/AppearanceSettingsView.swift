import SwiftUI
import UIKit

struct AppearanceSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearancePreference") private var appearance = "dark"

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                }
                Section("Notifications") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("Open iOS Settings", destination: url)
                    }
                    Text("Reminders stay in GarageIQ even when notifications are turned off.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Privacy and AI") {
                    Text("Vehicle and maintenance data is stored on this device. When you use the assistant, the details described on that screen are sent to the GarageIQ backend and its AI provider.")
                    Text("General maintenance guidance only. For safety-critical concerns, consult a qualified technician.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("About") {
                    LabeledContent("App", value: "GarageIQ")
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                    Text("CPSC 411 Mobile Application Development")
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(GarageTheme.background)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
