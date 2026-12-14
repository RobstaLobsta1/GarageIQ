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
        LazyVStack(alignment: .leading, spacing: 12) {
            if reminders.isEmpty {
                Text("No maintenance scheduled yet.").foregroundStyle(.secondary)
            }
            ForEach(Array(reminders.prefix(limit ?? reminders.count))) { reminder in
                reminderCard(reminder)
            }
            if let limit, reminders.count > limit {
                Text("View all \(reminders.count) schedules in Reminders.")
                    .font(.caption).foregroundStyle(.secondary)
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
        .alert("Reminder", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) { error = nil }
        } message: { Text(error ?? "Please try again.") }
    }

    private func reminderCard(_ reminder: MaintenanceReminder) -> some View {
        let status = status(for: reminder)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "wrench.and.screwdriver")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(GarageTheme.accent)
                    .frame(width: 40, height: 40)
                    .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(reminder.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let vehicle = reminder.vehicle {
                        Text("\(String(vehicle.year)) \(vehicle.make) \(vehicle.model)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                Menu {
                    Button("Edit reminder", systemImage: "pencil") { pendingEdit = reminder }
                    Button(reminder.notificationEnabled ? "Turn alerts off" : "Enable alert", systemImage: reminder.notificationEnabled ? "bell.slash" : "bell") { toggleAlert(reminder) }
                        .disabled(updatingAlertID != nil)
                    Button("Delete", systemImage: "trash", role: .destructive) { pendingDeletion = reminder }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Options for \(reminder.title)")
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle().fill(status.color).frame(width: 6, height: 6).accessibilityHidden(true)
                    Text(status.label.uppercased())
                        .font(.caption2.weight(.bold)).tracking(0.6)
                }
                .foregroundStyle(status.color)
                .accessibilityElement(children: .combine)

                if let date = reminder.dueDate {
                    Label("Due \(date.formatted(date: .abbreviated, time: .omitted))", systemImage: "calendar")
                        .font(.subheadline)
                }
                if let mileage = reminder.dueMileage {
                    Label("Due at \(mileage.formatted()) miles", systemImage: "gauge.with.dots.needle.50percent")
                        .font(.subheadline)
                    if let vehicle = reminder.vehicle {
                        if vehicle.estimatedMilesPerPeriod != nil, let forecast = vehicle.estimatedDueDate(for: mileage) {
                            Text("Estimated mileage due: \(forecast.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        let current = max(vehicle.currentMileage, vehicle.estimatedMileage())
                        Text(current >= mileage ? "Mileage reached (estimated if enabled)" : "\((mileage - current).formatted()) miles remaining")
                            .font(.caption).foregroundStyle(current >= mileage ? Color.orange : Color.secondary)
                    }
                }
                if let months = reminder.repeatMonths {
                    Text("Repeats every \(months) months").font(.caption).foregroundStyle(.secondary)
                }
                if let miles = reminder.repeatMiles {
                    Text("Repeats every \(miles.formatted()) miles").font(.caption).foregroundStyle(.secondary)
                }
                if !reminder.notes.isEmpty {
                    Text(reminder.notes).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { cardActions(reminder) }
                VStack(alignment: .leading, spacing: 8) { cardActions(reminder) }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(GarageTheme.border.opacity(0.25), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func cardActions(_ reminder: MaintenanceReminder) -> some View {
        Button("Complete & record", systemImage: "checkmark") { pendingCompletion = reminder }
            .buttonStyle(GaragePrimaryButtonStyle())
            .tint(GarageTheme.accent)
            .accessibilityLabel("Complete and record \(reminder.title)")
        Button("Edit", systemImage: "pencil") { pendingEdit = reminder }
            .buttonStyle(.bordered)
            .tint(GarageTheme.accent)
            .accessibilityLabel("Edit \(reminder.title)")
    }

    private func status(for reminder: MaintenanceReminder, now: Date = .now) -> (label: String, color: Color) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        if let date = reminder.dueDate {
            let dueDay = calendar.startOfDay(for: date)
            if dueDay < today { return ("Overdue", .red) }
        }
        if let mileage = reminder.dueMileage, let vehicle = reminder.vehicle, vehicle.currentMileage > mileage {
            return ("Overdue", .red)
        }
        if let date = reminder.dueDate, calendar.startOfDay(for: date) == today {
            return ("Due today", .orange)
        }
        if let mileage = reminder.dueMileage, let vehicle = reminder.vehicle {
            let estimatedMileage = max(vehicle.currentMileage, vehicle.estimatedMileage(at: now))
            if vehicle.currentMileage == mileage { return ("Due now", .orange) }
            if estimatedMileage >= mileage { return ("Estimated due", .orange) }
            if mileage - estimatedMileage <= 500 { return ("Due soon", .orange) }
        }
        if let date = reminder.dueDate, let soon = calendar.date(byAdding: .day, value: 30, to: today), date < soon {
            return ("Due soon", .orange)
        }
        return ("Scheduled", GarageTheme.accent)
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
