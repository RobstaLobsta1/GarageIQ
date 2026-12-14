import SwiftUI
import SwiftData

struct ScheduleMaintenanceView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Vehicle.dateAdded, order: .reverse) private var vehicles: [Vehicle]
    private let reminder: MaintenanceReminder?
    @State private var vehicleID: UUID?
    @State private var title: String
    @State private var useDate: Bool
    @State private var dueDate: Date
    @State private var useMileage: Bool
    @State private var dueMileage: String
    @State private var months: String
    @State private var miles: String
    @State private var notes: String
    @State private var notifications: Bool
    @State private var error: String?
    @State private var alertMessage: String?
    @State private var saving = false

    init(reminder: MaintenanceReminder? = nil, vehicle: Vehicle? = nil) {
        self.reminder = reminder
        _vehicleID = State(initialValue: reminder?.vehicle?.id ?? vehicle?.id)
        _title = State(initialValue: reminder?.title ?? "Oil Change")
        _useDate = State(initialValue: reminder == nil || reminder?.dueDate != nil)
        _dueDate = State(initialValue: reminder?.dueDate ?? .now)
        _useMileage = State(initialValue: reminder?.dueMileage != nil)
        _dueMileage = State(initialValue: reminder?.dueMileage.map(String.init) ?? "")
        _months = State(initialValue: reminder?.repeatMonths.map(String.init) ?? "")
        _miles = State(initialValue: reminder?.repeatMiles.map(String.init) ?? "")
        _notes = State(initialValue: reminder?.notes ?? "")
        _notifications = State(initialValue: reminder?.notificationEnabled ?? false)
    }

    var body: some View {
        NavigationStack {
            Form {
                if vehicles.isEmpty { Text("Add a vehicle in Garage before scheduling maintenance.").foregroundStyle(.secondary) }
                Section("Service") {
                    Picker("Vehicle", selection: $vehicleID) {
                        Text("Choose vehicle").tag(Optional<UUID>.none)
                        ForEach(vehicles) { vehicle in
                            Text("\(String(vehicle.year)) \(vehicle.make) \(vehicle.model)").tag(Optional(vehicle.id))
                        }
                    }
                    TextField("Service title", text: $title)
                }
                Section {
                    Toggle("Due by date", isOn: $useDate)
                    if useDate {
                        DatePicker("Due date", selection: $dueDate, displayedComponents: .date)
                        TextField("Repeat every … months (optional)", text: $months).keyboardType(.numberPad)
                    }
                    Toggle("Due by mileage", isOn: $useMileage)
                    if useMileage {
                        TextField("Due at mileage", text: $dueMileage).keyboardType(.numberPad)
                        TextField("Repeat every … miles (optional)", text: $miles).keyboardType(.numberPad)
                    }
                } header: { Text("Schedule") } footer: {
                    Text("Choose a date, mileage, or both—whichever comes first. Repeat intervals start from the date and mileage of the recorded service. Leave intervals blank for a one-time service.")
                }
                Section("Notes") { TextField("Notes", text: $notes, axis: .vertical) }
                Section {
                    Toggle("Notify me before service is due", isOn: $notifications)
                } header: { Text("Alert") } footer: {
                    Text("Alerts use the date or an estimated mileage deadline. GarageIQ keeps the reminder even if notifications are unavailable.")
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
            }
            .disabled(saving)
            .scrollContentBackground(.hidden)
            .background(GarageTheme.background)
            .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle(reminder == nil ? "Schedule Service" : "Edit Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.disabled(vehicles.isEmpty || saving)
                }
            }
            .onAppear { if vehicleID == nil { vehicleID = vehicles.first?.id } }
            .alert("Reminder Saved", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
                Button("OK") { alertMessage = nil; dismiss() }
            } message: { Text(alertMessage ?? "") }
        }
    }

    @MainActor private func save() async {
        guard !saving else { return }
        guard let vehicle = vehicles.first(where: { $0.id == vehicleID }) else { error = "Choose a vehicle in your Garage."; return }
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let monthText = months.trimmingCharacters(in: .whitespacesAndNewlines)
        let mileText = miles.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedTitle.isEmpty, useDate || useMileage else { error = "Enter a service title and enable at least one deadline."; return }
        let deadline = Int(dueMileage.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !useMileage || deadline.map({ $0 >= 0 }) == true else { error = "Due mileage must be a nonnegative whole number."; return }
        guard !useDate || monthText.isEmpty || Int(monthText).map({ (1...1200).contains($0) }) == true else { error = "Repeat months must be a whole number from 1 to 1200."; return }
        guard !useMileage || mileText.isEmpty || Int(mileText).map({ (1...10000000).contains($0) }) == true else { error = "Repeat miles must be a whole number from 1 to 10,000,000."; return }
        saving = true
        defer { saving = false }
        let saved = reminder ?? MaintenanceReminder(vehicle: vehicle, title: cleanedTitle)
        if reminder == nil { context.insert(saved) }
        saved.vehicle = vehicle
        saved.title = cleanedTitle
        saved.dueDate = useDate ? dueDate : nil
        saved.dueMileage = useMileage ? deadline : nil
        saved.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.repeatMonths = useDate ? Int(monthText) : nil
        saved.repeatMiles = useMileage ? Int(mileText) : nil
        saved.notificationEnabled = notifications
        do { try context.save() }
        catch { context.rollback(); self.error = "Could not save the reminder. Please try again."; return }

        guard notifications else {
            ReminderNotificationService.cancel(saved)
            dismiss()
            return
        }
        switch await ReminderNotificationService.enableAndSchedule(saved) {
        case .scheduled:
            dismiss()
        case .noUpcomingDate:
            alertMessage = "The reminder is saved. There is no future date to schedule an alert yet; check the deadline or driving forecast."
        case .denied, .failed:
            saved.notificationEnabled = false
            do { try context.save() }
            catch { context.rollback() }
            ReminderNotificationService.cancel(saved)
            alertMessage = "The reminder is saved in GarageIQ, but an alert could not be scheduled. Check notification permissions in Settings and try again."
        }
    }
}
