import SwiftUI
import SwiftData

struct UpdateOdometerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let vehicle: Vehicle
    @State private var mileage: String
    @State private var error: String?

    init(vehicle: Vehicle) {
        self.vehicle = vehicle
        _mileage = State(initialValue: String(vehicle.currentMileage))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("\(vehicle.year) \(vehicle.make) \(vehicle.model)", systemImage: "car.fill")
                } header: { Text("Vehicle") }
                .listRowBackground(GarageTheme.surface)
                Section {
                    TextField("Current mileage", text: $mileage).keyboardType(.numberPad)
                    Text("Last confirmed: \(vehicle.currentMileage.formatted()) mi")
                        .font(.caption).foregroundStyle(.secondary)
                } header: { Text("Odometer") } footer: {
                    Text("New readings improve your mileage forecast. To correct a lower reading, edit the vehicle in Garage.")
                }
                .listRowBackground(GarageTheme.surface)
                if let error { Section { Text(error).foregroundStyle(.red) } }
            }
            .scrollContentBackground(.hidden).background(GarageTheme.background)
            .navigationTitle("Update Odometer").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
    }

    private func save() {
        guard let value = Int(mileage), value >= vehicle.currentMileage else {
            error = "Enter a mileage at least as high as the current reading."
            return
        }
        vehicle.confirmMileage(value, at: .now)
        do {
            try context.save()
            Task { await ReminderNotificationService.refresh(vehicle: vehicle) }
            dismiss()
        }
        catch { context.rollback(); self.error = "Could not save the reading. Please try again." }
    }
}
