import SwiftUI
import SwiftData

struct ScheduledMaintenanceList: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<MaintenanceReminder> { !$0.completed }, sort: \MaintenanceReminder.dueDate)
    private var reminders: [MaintenanceReminder]
    @State private var pendingCompletion: MaintenanceReminder?
    @State private var pendingDeletion: MaintenanceReminder?
    @State private var pendingEdit: MaintenanceReminder?
    @State private var updatingAlertID: UUID?
    @State private var error: String?
    var limit: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if reminders.isEmpty {
                Text("No maintenance scheduled yet.").foregroundStyle(.secondary)
            }
            ForEach(Array(reminders.prefix(limit ?? reminders.count))) { reminder in
                VStack(alignment: .leading, spacing: 6) {
                    Text(reminder.title).font(.headline)
                    if let vehicle = reminder.vehicle {
                        Text("\(String(vehicle.year)) \(vehicle.make) \(vehicle.model)").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let date = reminder.dueDate {
                        Text("Due \(date.formatted(date: .abbreviated, time: .omitted))")
                            .foregroundStyle(Calendar.current.startOfDay(for: date) < Calendar.current.startOfDay(for: .now) ? .red : .primary)
                    }
                    if let mileage = reminder.dueMileage {
                        Text("Due at \(mileage.formatted()) miles")
                        if let vehicle = reminder.vehicle {
                            if vehicle.estimatedMilesPerPeriod != nil, let forecast = vehicle.estimatedDueDate(for: mileage) {
                                Text("Estimated mileage due: \(forecast.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Text(vehicle.estimatedMileage() >= mileage ? "Mileage reached (estimated if enabled)" : "\((mileage - vehicle.estimatedMileage()).formatted()) miles remaining")
                                .font(.caption).foregroundStyle(vehicle.estimatedMileage() >= mileage ? .red : .secondary)
                        }
                    }
                    if let months = reminder.repeatMonths { Text("Repeats every \(months) months").font(.caption) }
                    if let miles = reminder.repeatMiles { Text("Repeats every \(miles.formatted()) miles").font(.caption) }
                    if !reminder.notes.isEmpty { Text(reminder.notes).font(.caption) }
                    HStack {
                        Button("Complete & record") { pendingCompletion = reminder }.buttonStyle(.bordered)
                        Menu("More", systemImage: "ellipsis.circle") {
                            Button("Edit reminder", systemImage: "pencil") { pendingEdit = reminder }
                            Button(reminder.notificationEnabled ? "Turn alerts off" : "Enable alert", systemImage: reminder.notificationEnabled ? "bell.slash" : "bell") { toggleAlert(reminder) }
                                .disabled(updatingAlertID != nil)
                            Button("Delete", systemImage: "trash", role: .destructive) { pendingDeletion = reminder }
                        }
                    }
                }
                Divider()
            }
            if let limit, reminders.count > limit {
                Text("View all \(reminders.count) schedules in Reminders.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(item: $pendingCompletion) { reminder in
            if let vehicle = reminder.vehicle { AddMaintenanceRecordView(vehicle: vehicle, reminder: reminder) }
            else { ContentUnavailableView("Vehicle Missing", systemImage: "exclamationmark.triangle", description: Text("This reminder is no longer linked to a vehicle.")) }
        }
        .sheet(item: $pendingEdit) { ScheduleMaintenanceView(reminder: $0) }
        .confirmationDialog("Delete this schedule?", isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let reminder = pendingDeletion {
                    let id = reminder.id.uuidString
                    context.delete(reminder)
                    do { try context.save(); ReminderNotificationService.cancel(ids: [id]) }
                    catch { context.rollback(); self.error = "The reminder could not be deleted. Please try again." }
                }
                pendingDeletion = nil
            }
        }
        .alert("Schedule Could Not Be Updated", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) { error = nil }
        } message: { Text(error ?? "Please try again.") }
    }

    @MainActor private func toggleAlert(_ reminder: MaintenanceReminder) {
        guard updatingAlertID == nil else { return }
        if reminder.notificationEnabled {
            reminder.notificationEnabled = false
            do {
                try context.save()
                ReminderNotificationService.cancel(reminder)
            } catch {
                context.rollback()
                self.error = "The alert setting could not be saved. Please try again."
            }
        } else {
            updatingAlertID = reminder.id
            reminder.notificationEnabled = true
            do { try context.save() }
            catch {
                context.rollback()
                updatingAlertID = nil
                self.error = "The alert setting could not be saved. Please try again."
                return
            }
            Task { @MainActor in
                let result = await ReminderNotificationService.enableAndSchedule(reminder)
                switch result {
                case .scheduled: break
                case .noUpcomingDate:
                    self.error = "The reminder is saved. No alert can be scheduled until it has a future date or a mileage forecast."
                case .denied, .failed:
                    reminder.notificationEnabled = false
                    do { try context.save() } catch { context.rollback() }
                    ReminderNotificationService.cancel(reminder)
                    self.error = "The reminder remains in GarageIQ. Enable notifications in Settings and try again."
                }
                updatingAlertID = nil
            }
        }
    }
}
