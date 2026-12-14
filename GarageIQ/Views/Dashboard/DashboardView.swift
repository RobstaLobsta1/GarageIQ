import SwiftUI
import SwiftData

struct DashboardView: View {
    @Binding var selectedTab: GarageTab
    @Query(sort: \Vehicle.dateAdded, order: .reverse) private var vehicles: [Vehicle]
    @Query private var maintenanceRecords: [MaintenanceRecord]
    @Query(filter: #Predicate<MaintenanceReminder> { !$0.completed }) private var reminders: [MaintenanceReminder]
    @AppStorage("selectedVehicleID") private var selectedVehicleID = ""
    @State private var showingSchedule = false
    @State private var showingAddVehicle = false
    @State private var serviceVehicle: Vehicle?

    private var selectedVehicle: Vehicle? {
        vehicles.first { $0.id.uuidString == selectedVehicleID } ?? vehicles.first
    }

    var body: some View {
        NavigationStack {
            Group {
                if let vehicle = selectedVehicle {
                    ScrollView {
                        TimelineView(.periodic(from: .now, by: 60)) { timeline in
                            let records = maintenanceRecords.filter { $0.vehicle?.id == vehicle.id }
                            VStack(alignment: .leading, spacing: 24) {
                                intro
                                VehicleStatusCard(vehicles: vehicles, selectedVehicleID: $selectedVehicleID, now: timeline.date)
                                quickActions(for: vehicle)
                                upcoming(for: vehicle, now: timeline.date)
                                recentServices(records)
                                insightsLink
                                assistantLink(for: vehicle)
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 12)
                            .padding(.bottom, 32)
                        }
                    }
                } else {
                    ContentUnavailableView {
                        Label("Start your garage", systemImage: "car.side")
                    } description: {
                        Text("Add your first vehicle to keep its mileage, service history, and reminders together.")
                    } actions: {
                        Button("Add Vehicle") { showingAddVehicle = true }
                            .buttonStyle(GaragePrimaryButtonStyle())
                    }
                }
            }
            .background(GarageTheme.background)
            .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle("GarageIQ")
            .navigationBarTitleDisplayMode(.inline)
            .appearanceSettings()
            .sheet(isPresented: $showingSchedule) { ScheduleMaintenanceView(vehicle: selectedVehicle) }
            .sheet(isPresented: $showingAddVehicle) { AddVehicleView() }
            .sheet(item: $serviceVehicle) { AddMaintenanceRecordView(vehicle: $0) }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("OVERVIEW").font(.caption2.weight(.bold)).tracking(1.5).foregroundStyle(GarageTheme.accent)
            Text("Your garage, at a glance.").font(.title2.weight(.bold))
            Text("Your vehicle care, all in one place.").font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func quickActions(for vehicle: Vehicle) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { actionButtons(for: vehicle) }
            VStack(spacing: 10) { actionButtons(for: vehicle) }
        }
    }

    @ViewBuilder private func actionButtons(for vehicle: Vehicle) -> some View {
        Button { serviceVehicle = vehicle } label: {
            Label("Add service", systemImage: "plus")
                .frame(maxWidth: .infinity).frame(minHeight: 24)
        }
        .buttonStyle(GaragePrimaryButtonStyle())
        Button { showingSchedule = true } label: {
            Label("Set reminder", systemImage: "calendar.badge.plus")
                .frame(maxWidth: .infinity).frame(minHeight: 24)
        }
        .buttonStyle(.bordered)
    }

    private func upcoming(for vehicle: Vehicle, now: Date) -> some View {
        let items = reminders.filter { $0.vehicle?.id == vehicle.id }.sorted {
            let left = reminderPriority($0, vehicle: vehicle, now: now)
            let right = reminderPriority($1, vehicle: vehicle, now: now)
            if left != right { return left < right }
            let leftDate = reminderDate($0, vehicle: vehicle, now: now) ?? .distantFuture
            let rightDate = reminderDate($1, vehicle: vehicle, now: now) ?? .distantFuture
            return leftDate == rightDate ? $0.title.localizedStandardCompare($1.title) == .orderedAscending : leftDate < rightDate
        }
        return VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Coming up", action: "See all") { selectedTab = .reminders }
            if items.isEmpty {
                compactEmpty(icon: "calendar.badge.checkmark", title: "All clear", message: "No reminders scheduled for this vehicle.")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.prefix(2))) { reminder in
                        reminderRow(reminder, vehicle: vehicle, now: now)
                        if reminder.id != items.prefix(2).last?.id { Divider().padding(.leading, 58) }
                    }
                }
                .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
            }
        }
    }

    private func reminderRow(_ reminder: MaintenanceReminder, vehicle: Vehicle, now: Date) -> some View {
        let priority = reminderPriority(reminder, vehicle: vehicle, now: now)
        return HStack(spacing: 12) {
            Image(systemName: "wrench.and.screwdriver")
                .font(.body.weight(.medium)).foregroundStyle(GarageTheme.accent)
                .frame(width: 42, height: 42)
                .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(reminder.title).font(.subheadline.weight(.semibold))
                if let date = reminder.dueDate {
                    Text("Due \(date.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let mileage = reminder.dueMileage {
                    let current = max(vehicle.currentMileage, vehicle.estimatedMileage(at: now))
                    Text(current >= mileage ? "\(mileage.formatted()) mi · \(vehicle.currentMileage >= mileage ? "reached" : "estimated reached")" : "\((mileage - current).formatted()) mi remaining\(vehicle.estimatedMilesPerPeriod != nil ? " (estimated)" : "")")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            if priority < 2 {
                Text(priority == 0 ? dueStatus(reminder, vehicle: vehicle, now: now) : "Soon")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(priority == 0 ? Color.red : Color.orange)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background((priority == 0 ? Color.red : Color.orange).opacity(0.12), in: Capsule())
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func recentServices(_ records: [MaintenanceRecord]) -> some View {
        let recent = records.sorted { $0.date > $1.date }.prefix(2)
        return VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Recent service", action: "History") { selectedTab = .maintenance }
            if recent.isEmpty {
                compactEmpty(icon: "clock.arrow.circlepath", title: "No services yet", message: "Your service history will appear here.")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(recent)) { record in
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.seal")
                                .foregroundStyle(GarageTheme.accent)
                                .frame(width: 42, height: 42)
                                .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(record.serviceType).font(.subheadline.weight(.semibold))
                                Text("\(record.date.formatted(date: .abbreviated, time: .omitted)) · \(record.mileage.formatted()) mi")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let cost = record.cost { Text(cost.formatted(.currency(code: "USD"))).font(.subheadline.weight(.medium)) }
                        }
                        .padding(14)
                        if record.id != recent.last?.id { Divider().padding(.leading, 58) }
                    }
                }
                .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
            }
        }
    }

    private var insightsLink: some View {
        NavigationLink {
            VehicleInsightsView(selectedVehicleID: $selectedVehicleID)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.title3).foregroundStyle(GarageTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Vehicle insights").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text("Mileage, spending, and calendar").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(16)
            .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }

    private func assistantLink(for vehicle: Vehicle) -> some View {
        NavigationLink {
            AssistantView(initialVehicleID: vehicle.id)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.title3).foregroundStyle(GarageTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Analyze my vehicle").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text("Get a thoughtful maintenance overview").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(16)
            .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }

    private func sectionHeader(_ title: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Button(action, action: perform).font(.subheadline.weight(.medium))
        }
    }

    private func compactEmpty(icon: String, title: String, message: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(GarageTheme.accent)
                .frame(width: 42, height: 42)
                .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private func reminderPriority(_ reminder: MaintenanceReminder, vehicle: Vehicle, now: Date) -> Int {
        let today = Calendar.current.startOfDay(for: now)
        if let date = reminder.dueDate, Calendar.current.startOfDay(for: date) <= today { return 0 }
        let current = max(vehicle.currentMileage, vehicle.estimatedMileage(at: now))
        if let mileage = reminder.dueMileage, mileage <= current { return 0 }
        if let date = reminder.dueDate, let soon = Calendar.current.date(byAdding: .day, value: 30, to: today), date < soon { return 1 }
        if let mileage = reminder.dueMileage, mileage > current, mileage - current <= 500 { return 1 }
        return 2
    }

    private func dueStatus(_ reminder: MaintenanceReminder, vehicle: Vehicle, now: Date) -> String {
        if let date = reminder.dueDate, Calendar.current.startOfDay(for: date) < Calendar.current.startOfDay(for: now) { return "Overdue" }
        if let mileage = reminder.dueMileage, vehicle.currentMileage > mileage { return "Overdue" }
        if let mileage = reminder.dueMileage, vehicle.currentMileage < mileage, vehicle.estimatedMileage(at: now) >= mileage { return "Estimated due" }
        return "Due now"
    }

    private func reminderDate(_ reminder: MaintenanceReminder, vehicle: Vehicle, now: Date) -> Date? {
        var dates: [Date] = []
        if let date = reminder.dueDate { dates.append(date) }
        if let mileage = reminder.dueMileage, let date = vehicle.estimatedDueDate(for: mileage, now: now) { dates.append(date) }
        return dates.min()
    }
}

private struct VehicleInsightsView: View {
    @Binding var selectedVehicleID: String
    @Query(sort: \Vehicle.dateAdded, order: .reverse) private var vehicles: [Vehicle]
    @Query private var maintenanceRecords: [MaintenanceRecord]
    @State private var showingSchedule = false

    private var selectedVehicle: Vehicle? {
        vehicles.first { $0.id.uuidString == selectedVehicleID } ?? vehicles.first
    }

    var body: some View {
        Group {
            if let vehicle = selectedVehicle {
                ScrollView {
                    TimelineView(.periodic(from: .now, by: 60)) { timeline in
                        let records = maintenanceRecords.filter { $0.vehicle?.id == vehicle.id }
                        VStack(spacing: 20) {
                            Text("\(vehicle.year) \(vehicle.make) \(vehicle.model)")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            MileageGraphCard(vehicles: [vehicle], selectedVehicleID: $selectedVehicleID, now: timeline.date)
                            MonthlyMaintenanceCostCard(
                                summary: MonthlyMaintenanceSummary(records: records, now: timeline.date),
                                allVehiclesSummary: MonthlyMaintenanceSummary(records: maintenanceRecords, now: timeline.date),
                                date: timeline.date
                            )
                            spending(records)
                            VStack(alignment: .leading, spacing: 16) {
                                Text("Maintenance calendar").font(.headline)
                                MaintenanceCalendarView(now: timeline.date, vehicleID: vehicle.id)
                                Button("Schedule Service", systemImage: "plus") { showingSchedule = true }
                                    .buttonStyle(.bordered)
                            }
                            .padding(20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
                        }
                        .padding(20)
                    }
                }
            } else {
                ContentUnavailableView("No Vehicle Selected", systemImage: "car", description: Text("Add a vehicle to see insights."))
            }
        }
        .background(GarageTheme.background)
        .navigationTitle("Vehicle insights")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingSchedule) { ScheduleMaintenanceView(vehicle: selectedVehicle) }
    }

    private func spending(_ records: [MaintenanceRecord]) -> some View {
        let priced = records.filter { $0.cost != nil }
        let total = priced.reduce(Decimal.zero) { $0 + ($1.cost ?? .zero) }
        let totalsByType = Dictionary(grouping: priced, by: \.serviceType).map { type, values in
            (type, values.reduce(Decimal.zero) { $0 + ($1.cost ?? .zero) })
        }.sorted { $0.1 > $1.1 }
        return VStack(alignment: .leading, spacing: 8) {
            Label("Recorded spending", systemImage: "dollarsign.circle").font(.headline)
            if priced.isEmpty {
                Text("No service costs recorded for this vehicle yet.").foregroundStyle(.secondary)
            } else {
                Text("Total: \(total.formatted(.currency(code: "USD")))").font(.title3.bold())
                Text("Average per priced service: \((total / Decimal(priced.count)).formatted(.currency(code: "USD")))")
                    .font(.subheadline).foregroundStyle(.secondary)
                ForEach(Array(totalsByType.prefix(3).enumerated()), id: \.offset) { _, category in
                    HStack { Text(category.0); Spacer(); Text(category.1.formatted(.currency(code: "USD"))) }.font(.subheadline)
                }
            }
            if records.count > priced.count {
                Text("\(records.count - priced.count) service(s) without a cost are excluded.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
    }
}

#Preview {
    DashboardView(selectedTab: .constant(.home))
        .modelContainer(for: [Vehicle.self, MaintenanceRecord.self, MaintenanceReminder.self, ChatConversation.self], inMemory: true)
}
