import Foundation
import UserNotifications

/// Notification requests mirror saved reminders; reminders remain available without alerts.
@MainActor
enum ReminderNotificationService {
    enum Result {
        case scheduled
        case noUpcomingDate
        case denied
        case failed
    }

    static func enableAndSchedule(_ reminder: MaintenanceReminder) async -> Result {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            guard granted else { return .denied }
            return await schedule(reminder)
        } catch { return .failed }
    }

    @discardableResult
    static func schedule(_ reminder: MaintenanceReminder) async -> Result {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [reminder.id.uuidString])
        guard reminder.notificationEnabled, !reminder.completed,
              let date = notificationDate(for: reminder) else { return .noUpcomingDate }
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.vehicle.map { "Maintenance is due soon for \($0.year) \($0.make) \($0.model)." } ?? "Maintenance is due soon."
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date), repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: reminder.id.uuidString, content: content, trigger: trigger))
            return .scheduled
        } catch { return .failed }
    }

    /// Refresh projected mileage alerts after odometer or service history changes.
    static func refresh(vehicle: Vehicle) async {
        for reminder in vehicle.maintenanceReminders where reminder.notificationEnabled && !reminder.completed {
            await schedule(reminder)
        }
    }

    static func cancel(_ reminder: MaintenanceReminder) { cancel(ids: [reminder.id.uuidString]) }

    static func cancel(ids: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    static func notificationDate(for reminder: MaintenanceReminder, now: Date = .now) -> Date? {
        let calendar = Calendar.current
        var deadlines: [Date] = []
        if let due = reminder.dueDate {
            // Date-only deadlines alert at 9 AM, rather than inheriting an arbitrary picker time.
            if let dueTime = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: due),
               calendar.startOfDay(for: due) >= calendar.startOfDay(for: now) {
                deadlines.append(dueTime)
            }
        }
        if let mileage = reminder.dueMileage, let vehicle = reminder.vehicle,
           let due = vehicle.estimatedDueDate(for: mileage, now: now), due > now {
            deadlines.append(due)
        }
        guard let due = deadlines.min() else { return nil }
        let advance = calendar.date(byAdding: .day, value: -1, to: due) ?? due
        // If advance notice has passed, schedule at the due time if it is still ahead.
        return advance > now ? advance : (due > now ? due : nil)
    }
}
