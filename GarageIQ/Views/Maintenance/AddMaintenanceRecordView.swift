import SwiftUI
import SwiftData

struct AddMaintenanceRecordView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var form: MaintenanceFormData
    @State private var showValidation = false
    @State private var saveError: String?
    private let vehicle: Vehicle
    private let record: MaintenanceRecord?
    private let reminder: MaintenanceReminder?

    init(vehicle: Vehicle, record: MaintenanceRecord? = nil, reminder: MaintenanceReminder? = nil) {
        self.vehicle = vehicle
        self.record = record
        self.reminder = reminder
        _form = State(initialValue: MaintenanceFormData(vehicle: vehicle, record: record, reminder: reminder))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(vehicle.nickname.isEmpty ? "\(String(vehicle.year)) \(vehicle.make) \(vehicle.model)" : vehicle.nickname)
                                .font(.headline)
                            if !vehicle.nickname.isEmpty {
                                Text("\(String(vehicle.year)) \(vehicle.make) \(vehicle.model)").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    } icon: {
                        Image(systemName: "car.fill").foregroundStyle(GarageTheme.accent)
                    }
                } header: { Text("Vehicle") }
                .listRowBackground(GarageTheme.surface)
                Section("Service details") {
                    TextField("Service type", text: $form.serviceType)
                    DatePicker("Date", selection: $form.date, displayedComponents: .date)
                    TextField("Mileage at service", text: $form.mileage)
                        .keyboardType(.numberPad)
                }
                .listRowBackground(GarageTheme.surface)
                Section {
                    TextField("Cost (optional)", text: $form.cost)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Shop", text: $form.shop)
                } header: {
                    Text("Cost and shop")
                } footer: {
                    Text("Use a decimal point (89.95); leave the cost blank if unknown.")
                }
                .listRowBackground(GarageTheme.surface)
                Section("Notes") {
                    TextField("Notes", text: $form.notes, axis: .vertical)
                        .lineLimit(3...8)
                }
                .listRowBackground(GarageTheme.surface)
                if showValidation && !form.validationErrors.isEmpty {
                    Section("Please check these fields") {
                        ForEach(form.validationErrors, id: \.self) { Text($0).foregroundStyle(.red) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(GarageTheme.background)
            .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle(record == nil ? (reminder == nil ? "Add Service" : "Complete Service") : "Edit Service")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .alert("Could Not Save Service", isPresented: Binding(
                get: { saveError != nil }, set: { if !$0 { saveError = nil } }
            )) {
                Button("OK", role: .cancel) { saveError = nil }
            } message: { Text(saveError ?? "Please try again.") }
        }
    }

    private func save() {
        showValidation = true
        guard form.validationErrors.isEmpty, let mileage = form.parsedMileage else { return }
        // Validate recurrence before mutating the SwiftData context so an overflow
        // cannot leave a partially inserted service or changed reminder behind.
        var nextMileage: Int?
        var nextDate: Date?
        if let reminder {
            if let miles = reminder.repeatMiles {
                let result = mileage.addingReportingOverflow(miles)
                guard !result.overflow else { saveError = "The next mileage is too large."; return }
                nextMileage = result.partialValue
            }
            if let months = reminder.repeatMonths {
                guard let date = Calendar.current.date(byAdding: .month, value: months, to: form.date) else {
                    saveError = "The next service date could not be calculated."; return
                }
                nextDate = date
            }
        }
        let savedRecord: MaintenanceRecord
        if let record {
            savedRecord = record
        } else {
            savedRecord = MaintenanceRecord(vehicle: vehicle, serviceType: form.serviceType, mileage: mileage)
            modelContext.insert(savedRecord)
        }
        form.apply(to: savedRecord)
        if let reminder {
            if reminder.repeatMonths == nil && reminder.repeatMiles == nil {
                reminder.completed = true
            } else {
                reminder.dueDate = nextDate
                reminder.dueMileage = nextMileage
            }
        }
        do {
            try modelContext.save()
            if let reminder, reminder.completed { ReminderNotificationService.cancel(reminder) }
            Task { await ReminderNotificationService.refresh(vehicle: vehicle) }
            dismiss()
        } catch {
            modelContext.rollback()
            saveError = "Your changes could not be saved. Please try again."
        }
    }
}
