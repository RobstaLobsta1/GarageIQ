import SwiftUI
import SwiftData
import UIKit

struct AppearanceSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage("appearancePreference") private var appearance = "dark"
    @AppStorage("selectedVehicleID") private var selectedVehicleID = ""
    @Query private var vehicles: [Vehicle]
    @State private var demoMessage: String?
    private let demoVehicleID = UUID(uuidString: "6F0DB6BB-4948-4D93-A626-9D25E8724E42")!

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
                Section("Sample data") {
                    Button(vehicles.contains { $0.id == demoVehicleID } ? "Select Sample Vehicle" : "Add Sample Vehicle", action: addSampleVehicle)
                    Text("Explore GarageIQ with a sample vehicle, service history, and reminders. Your existing data stays in place. Sample reminders do not send notifications.")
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
            .alert("Sample Vehicle", isPresented: Binding(
                get: { demoMessage != nil },
                set: { if !$0 { demoMessage = nil } }
            )) {
                Button("OK", role: .cancel) { demoMessage = nil }
            } message: {
                Text(demoMessage ?? "")
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func addSampleVehicle() {
        if let existing = vehicles.first(where: { $0.id == demoVehicleID }) {
            selectedVehicleID = existing.id.uuidString
            demoMessage = "Your sample vehicle is selected."
            return
        }

        let now = Date.now
        func days(_ offset: Int) -> Date {
            Calendar.current.date(byAdding: .day, value: offset, to: now) ?? now
        }

        let vehicle = Vehicle(nickname: "Sample Civic", year: 2022, make: "Honda", model: "Civic",
                              currentMileage: 34_400, dateAdded: days(-180))
        vehicle.id = demoVehicleID
        vehicle.estimatedMilesPerPeriod = 220
        vehicle.drivingPeriod = "Weekly"
        vehicle.drivingPurpose = "Mixed use"
        vehicle.estimateStartDate = days(-180)
        vehicle.estimateStartMileage = 34_400
        vehicle.drivingHistoryStartDate = days(-180)
        vehicle.addHistoricalMileage(34_400, at: days(-180))
        vehicle.confirmMileage(36_600, at: days(-100))
        vehicle.confirmMileage(38_800, at: days(-30))
        vehicle.confirmMileage(39_800, at: now)
        modelContext.insert(vehicle)

        let records = [
            MaintenanceRecord(vehicle: vehicle, serviceType: "Oil and filter change", date: days(-120), mileage: 35_900, cost: 74.95, shopName: "Sample Auto Care"),
            MaintenanceRecord(vehicle: vehicle, serviceType: "Tire rotation", date: days(-45), mileage: 38_300, cost: 35, shopName: "Sample Auto Care"),
            MaintenanceRecord(vehicle: vehicle, serviceType: "Cabin air filter", date: days(-10), mileage: 39_500, cost: 49.95, shopName: "Sample Auto Care")
        ]
        let oilReminder = MaintenanceReminder(vehicle: vehicle, title: "Oil and filter change", dueDate: days(21), dueMileage: 40_500)
        oilReminder.repeatMonths = 6
        oilReminder.repeatMiles = 5_000
        let tireReminder = MaintenanceReminder(vehicle: vehicle, title: "Tire rotation", dueDate: days(60), dueMileage: 43_300)
        tireReminder.repeatMonths = 6
        tireReminder.repeatMiles = 5_000
        records.forEach { modelContext.insert($0) }
        [oilReminder, tireReminder].forEach { modelContext.insert($0) }

        do {
            try modelContext.save()
            selectedVehicleID = vehicle.id.uuidString
            demoMessage = "Sample vehicle added and selected. You can remove it from Garage whenever you’re done."
        } catch {
            modelContext.rollback()
            demoMessage = "The sample vehicle couldn’t be saved. Please try again."
        }
    }
}
