import SwiftUI
import SwiftData

struct DashboardView: View {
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
                        // Refresh estimates and month boundaries while the dashboard is open.
                        TimelineView(.periodic(from: .now, by: 60)) { timeline in
                            let now = timeline.date
                            let records = maintenanceRecords.filter { $0.vehicle?.id == vehicle.id }
                            VStack(spacing: 20) {
                                VehicleStatusCard(vehicles: vehicles, selectedVehicleID: $selectedVehicleID, now: now)
                                actions(for: vehicle)
                                upcoming(for: vehicle, now: now)
                                recentServices(records)
                                spending(records)
                                MileageGraphCard(vehicles: vehicles, selectedVehicleID: $selectedVehicleID, now: now)
                                MonthlyMaintenanceCostCard(
                                    summary: MonthlyMaintenanceSummary(records: records, now: now),
                                    allVehiclesSummary: MonthlyMaintenanceSummary(records: maintenanceRecords, now: now),
                                    date: now
                                )
                                VStack(alignment: .leading, spacing: 16) {
                                    Text("Maintenance calendar").font(.headline)
                                    MaintenanceCalendarView(now: now, vehicleID: vehicle.id)
                                    Button("Schedule Service", systemImage: "plus") { showingSchedule = true }
                                        .buttonStyle(.bordered)
                                }
                                .padding(20)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
                            }
                        }
                        .padding()
                    }
                } else {
                    ContentUnavailableView {
                        Label("Your Garage Is Empty", systemImage: "car")
                    } description: {
                        Text("Add your first vehicle to start tracking maintenance.")
                    } actions: {
                        Button("Add Vehicle") { showingAddVehicle = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .background(GarageTheme.background)
            .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle("Dashboard")
            .appearanceSettings()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink { ChatView() } label: { Label("Assistant chat", systemImage: "bubble.left.and.bubble.right") }
                }
            }
            .sheet(isPresented: $showingSchedule) { ScheduleMaintenanceView(vehicle: selectedVehicle) }
            .sheet(isPresented: $showingAddVehicle) { AddVehicleView() }
            .sheet(item: $serviceVehicle) { AddMaintenanceRecordView(vehicle: $0) }
        }
    }

    private func actions(for vehicle: Vehicle) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack { actionButtons(for: vehicle) }
            VStack(alignment: .leading) { actionButtons(for: vehicle) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func actionButtons(for vehicle: Vehicle) -> some View {
        Button("Add Service", systemImage: "plus") { serviceVehicle = vehicle }
            .buttonStyle(.bordered)
        NavigationLink {
            AssistantView(initialVehicleID: vehicle.id)
        } label: {
            Label("Analyze My Vehicle", systemImage: "sparkles")
        }
        .buttonStyle(.bordered)
    }

    private func upcoming(for vehicle: Vehicle, now: Date) -> some View {
        let items = reminders.filter { $0.vehicle?.id == vehicle.id }.sorted {
            let leftStatus = reminderPriority($0, vehicle: vehicle, now: now)
            let rightStatus = reminderPriority($1, vehicle: vehicle, now: now)
            if leftStatus != rightStatus { return leftStatus < rightStatus }
            let leftDate = reminderDate($0, vehicle: vehicle, now: now) ?? .distantFuture
            let rightDate = reminderDate($1, vehicle: vehicle, now: now) ?? .distantFuture
            if leftDate != rightDate { return leftDate < rightDate }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
        return VStack(alignment: .leading, spacing: 12) {
            Label("Upcoming maintenance", systemImage: "bell").font(.headline)
            if items.isEmpty {
                Text("No upcoming reminders for this vehicle.").foregroundStyle(.secondary)
            }
            ForEach(Array(items.prefix(3))) { reminder in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(reminder.title).font(.subheadline.bold())
                        Spacer()
                        let priority = reminderPriority(reminder, vehicle: vehicle, now: now)
                        if priority < 2 {
                            Text(priority == 0 ? dueStatus(reminder, vehicle: vehicle, now: now) : "Due soon")
                                .font(.caption.bold()).foregroundStyle(priority == 0 ? .red : .orange)
                        }
                    }
                    if let dueDate = reminder.dueDate {
                        Text("Due \(dueDate.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let dueMileage = reminder.dueMileage {
                        let estimated = vehicle.estimatedMileage(at: now)
                        let current = max(vehicle.currentMileage, estimated)
                        let remaining = max(0, dueMileage - current)
                        Text(remaining == 0
                             ? "\(dueMileage.formatted()) miles · \(vehicle.currentMileage >= dueMileage ? "reached" : "estimated reached")"
                             : "\(remaining.formatted()) miles remaining\(vehicle.estimatedMilesPerPeriod != nil ? " (estimated)" : "")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if reminder.id != items.prefix(3).last?.id { Divider() }
            }
            if items.count > 3 {
                Text("View all \(items.count) reminders in Reminders.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    // An approaching date or odometer deadline takes precedence for combined reminders.
    private func reminderPriority(_ reminder: MaintenanceReminder, vehicle: Vehicle, now: Date) -> Int {
        let today = Calendar.current.startOfDay(for: now)
        if let date = reminder.dueDate {
            let day = Calendar.current.startOfDay(for: date)
            if day <= today { return 0 }
        }
        let current = max(vehicle.currentMileage, vehicle.estimatedMileage(at: now))
        if let mileage = reminder.dueMileage, mileage <= current { return 0 }
        if let date = reminder.dueDate,
           let soon = Calendar.current.date(byAdding: .day, value: 30, to: today), date < soon { return 1 }
        if let mileage = reminder.dueMileage, mileage > current, mileage - current <= 500 { return 1 }
        return 2
    }

    private func dueStatus(_ reminder: MaintenanceReminder, vehicle: Vehicle, now: Date) -> String {
        if let dueDate = reminder.dueDate,
           Calendar.current.startOfDay(for: dueDate) < Calendar.current.startOfDay(for: now) {
            return "Overdue"
        }
        if let dueMileage = reminder.dueMileage, vehicle.currentMileage > dueMileage {
            return "Overdue"
        }
        if let dueMileage = reminder.dueMileage,
           vehicle.currentMileage < dueMileage, vehicle.estimatedMileage(at: now) >= dueMileage {
            return "Estimated due"
        }
        return "Due now"
    }

    private func reminderDate(_ reminder: MaintenanceReminder, vehicle: Vehicle, now: Date) -> Date? {
        var dates: [Date] = []
        if let dueDate = reminder.dueDate { dates.append(dueDate) }
        if let dueMileage = reminder.dueMileage, let date = vehicle.estimatedDueDate(for: dueMileage, now: now) {
            dates.append(date)
        }
        return dates.min()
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
                    HStack { Text(category.0); Spacer(); Text(category.1.formatted(.currency(code: "USD"))) }
                        .font(.subheadline)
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

    private func recentServices(_ records: [MaintenanceRecord]) -> some View {
        let recent = records.sorted { $0.date > $1.date }.prefix(3)
        return VStack(alignment: .leading, spacing: 12) {
            Label("Recent services", systemImage: "wrench.and.screwdriver").font(.headline)
            if recent.isEmpty {
                Text("No maintenance records yet.").foregroundStyle(.secondary)
            }
            ForEach(Array(recent)) { record in
                VStack(alignment: .leading, spacing: 3) {
                    Text(record.serviceType).font(.subheadline.bold())
                    Text("\(record.date.formatted(date: .abbreviated, time: .omitted)) · \(record.mileage.formatted()) miles")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
    }
}

#Preview {
    DashboardView()
        .modelContainer(for: [Vehicle.self, MaintenanceRecord.self, MaintenanceReminder.self, ChatConversation.self], inMemory: true)
}
