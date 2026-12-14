import SwiftUI
import SwiftData

struct AddVehicleView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var form: VehicleFormData
    @State private var showValidation = false
    @State private var saveError: String?
    private let vehicle: Vehicle?

    init(vehicle: Vehicle? = nil) {
        self.vehicle = vehicle
        _form = State(initialValue: VehicleFormData(vehicle: vehicle))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Vehicle") {
                    TextField("Nickname", text: $form.nickname)
                    TextField("Year", text: $form.year)
                        .keyboardType(.numberPad)
                    TextField("Make", text: $form.make)
                    TextField("Model", text: $form.model)
                    TextField("Trim", text: $form.trim)
                    TextField(vehicle == nil ? "Confirmed odometer mileage" : "Correct odometer mileage", text: $form.currentMileage)
                        .keyboardType(.numberPad)
                }
                Section {
                    Group {
                        Picker("Vehicle use (required)", selection: $form.drivingPurpose) {
                            Text("Choose vehicle use").tag("")
                            ForEach(["Commuting", "School", "Work / deliveries", "Errands / family", "Leisure / trips", "Mixed use"], id: \.self) { Text($0) }
                        }
                        Picker("Estimate period", selection: $form.drivingPeriod) {
                            Text("Weekly").tag("Weekly")
                            Text("Monthly").tag("Monthly")
                        }
                        TextField("Expected miles per period (required)", text: $form.drivingMiles).keyboardType(.numberPad)
                        Text("Include all driving for this vehicle: round-trip commutes, work miles, errands, and trips.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if vehicle != nil {
                        Toggle("Confirm odometer reading as of today", isOn: $form.confirmOdometer)
                    }
                } header: { Text("Required driving profile") } footer: {
                    Text("Enter your vehicle use and typical total miles. Actual odometer and service readings continually refine your forecast. Estimates advance automatically with time, even while the app is closed. Monthly estimates use an average 30.44-day month. Vehicle use describes your routine; it does not add extra miles to your total. Confirm an actual odometer reading anytime to correct the estimate.")
                }
                if vehicle != nil {
                    Text("Use this field to correct an inaccurate reading. For normal updates, choose Update Odometer in Garage or Dashboard.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Optional details") {
                    TextField("VIN", text: $form.vin)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField("License plate", text: $form.licensePlate)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
                if showValidation && !form.validationErrors.isEmpty {
                    Section("Please check these fields") {
                        ForEach(form.validationErrors, id: \.self) { message in
                            Text(message).foregroundStyle(.red)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(GarageTheme.background)
            .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle(vehicle == nil ? "Add Vehicle" : "Edit Vehicle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
            .alert("Could Not Save Vehicle", isPresented: Binding(
                get: { saveError != nil },
                set: { if !$0 { saveError = nil } }
            )) {
                Button("OK", role: .cancel) { saveError = nil }
            } message: {
                Text(saveError ?? "Please try again.")
            }
        }
    }

    private func save() {
        showValidation = true
        guard form.validationErrors.isEmpty,
              let year = form.parsedYear,
              let mileage = form.parsedMileage else { return }

        // Draft fields only touch the persistent model after validation succeeds.
        let savedVehicle: Vehicle
        if let vehicle {
            savedVehicle = vehicle
        } else {
            savedVehicle = Vehicle(year: year, make: form.make, model: form.model, currentMileage: mileage)
            modelContext.insert(savedVehicle)
        }
        form.apply(to: savedVehicle)
        do {
            try modelContext.save()
            Task { await ReminderNotificationService.refresh(vehicle: savedVehicle) }
            dismiss()
        } catch {
            modelContext.rollback()
            saveError = "Your changes could not be saved. Please try again."
        }
    }
}

#Preview {
    AddVehicleView()
        .modelContainer(for: [Vehicle.self, MaintenanceRecord.self, MaintenanceReminder.self, ChatConversation.self], inMemory: true)
}
