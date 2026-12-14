import SwiftUI
import SwiftData

struct GarageView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Vehicle.dateAdded, order: .reverse) private var vehicles: [Vehicle]
    @AppStorage("selectedVehicleID") private var selectedVehicleID = ""
    @State private var showingAddVehicle = false
    @State private var vehicleToEdit: Vehicle?
    @State private var vehicleToDelete: Vehicle?
    @State private var vehicleForOdometer: Vehicle?
    @State private var deleteError: String?

    private var selectedVehicle: Vehicle? {
        vehicles.first { $0.id.uuidString == selectedVehicleID } ?? vehicles.first
    }

    var body: some View {
        NavigationStack {
            Group {
                if vehicles.isEmpty {
                    ContentUnavailableView {
                        Label("Your Garage Is Empty", systemImage: "car")
                    } description: {
                        Text("Add a vehicle to start tracking mileage and maintenance.")
                    } actions: {
                        Button("Add Vehicle") { showingAddVehicle = true }
                            .buttonStyle(GaragePrimaryButtonStyle())
                    }
                } else {
                    List {
                        Section {
                            ForEach(vehicles) { vehicle in
                                vehicleRow(vehicle)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button("Delete", role: .destructive) { vehicleToDelete = vehicle }
                                        Button("Edit") { vehicleToEdit = vehicle }.tint(GarageTheme.accent)
                                    }
                                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                        Button("Odometer", systemImage: "gauge.with.dots.needle.50percent") { vehicleForOdometer = vehicle }
                                            .tint(GarageTheme.accent)
                                    }
                            }
                        } header: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Your vehicles").font(.headline).foregroundStyle(.primary)
                                Text("Select a vehicle to see it across GarageIQ.")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            .textCase(nil)
                            .padding(.bottom, 6)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(GarageTheme.background)
            .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle("Garage")
            .navigationBarTitleDisplayMode(.inline)
            .appearanceSettings()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add Vehicle", systemImage: "plus") { showingAddVehicle = true }
                }
            }
            .sheet(isPresented: $showingAddVehicle) { AddVehicleView() }
            .sheet(item: $vehicleToEdit) { vehicle in AddVehicleView(vehicle: vehicle) }
            .sheet(item: $vehicleForOdometer) { UpdateOdometerView(vehicle: $0) }
            .confirmationDialog("Delete this vehicle?", isPresented: Binding(
                get: { vehicleToDelete != nil },
                set: { if !$0 { vehicleToDelete = nil } }
            ), titleVisibility: .visible) {
                Button("Delete Vehicle", role: .destructive) {
                    if let vehicle = vehicleToDelete { delete(vehicle) }
                    vehicleToDelete = nil
                }
                Button("Cancel", role: .cancel) { vehicleToDelete = nil }
            } message: {
                Text("This also deletes this vehicle’s saved maintenance records and reminders.")
            }
            .alert("Could Not Delete Vehicle", isPresented: Binding(
                get: { deleteError != nil },
                set: { if !$0 { deleteError = nil } }
            )) {
                Button("OK", role: .cancel) { deleteError = nil }
            } message: {
                Text(deleteError ?? "Please try again.")
            }
        }
    }

    private func vehicleRow(_ vehicle: Vehicle) -> some View {
        let isSelected = selectedVehicle?.id == vehicle.id
        let details = [String(vehicle.year), vehicle.make, vehicle.model, vehicle.trim]
            .filter { !$0.isEmpty }.joined(separator: " ")
        return HStack(alignment: .top, spacing: 12) {
            Button {
                selectedVehicleID = vehicle.id.uuidString
            } label: {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "car.fill")
                        .font(.headline)
                        .foregroundStyle(GarageTheme.accent)
                        .frame(width: 44, height: 44)
                        .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(vehicle.nickname.isEmpty ? details : vehicle.nickname)
                                .font(.headline).foregroundStyle(.primary)
                            if isSelected {
                                Text("Selected")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(GarageTheme.accent)
                            }
                        }
                        if !vehicle.nickname.isEmpty {
                            Text(details).font(.subheadline).foregroundStyle(.secondary)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(vehicle.currentMileage.formatted())
                                .font(.title3.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(.primary)
                            Text("mi confirmed").font(.caption).foregroundStyle(.secondary)
                        }
                        if vehicle.estimatedMilesPerPeriod != nil {
                            TimelineView(.periodic(from: .now, by: 60)) { timeline in
                                Text("≈ \(vehicle.estimatedMileage(at: timeline.date).formatted()) mi estimated")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(vehicle.nickname.isEmpty ? details : vehicle.nickname), \(vehicle.currentMileage.formatted()) miles confirmed\(isSelected ? ", selected" : "")")
            .accessibilityHint(isSelected ? "Selected vehicle" : "Select for dashboard and maintenance")

            VStack(spacing: 0) {
                Menu {
                if !isSelected {
                    Button("Select Vehicle", systemImage: "checkmark.circle") { selectedVehicleID = vehicle.id.uuidString }
                }
                Button("Update Mileage", systemImage: "gauge.with.dots.needle.50percent") { vehicleForOdometer = vehicle }
                Button("Edit Vehicle", systemImage: "pencil") { vehicleToEdit = vehicle }
                Button("Delete Vehicle", systemImage: "trash", role: .destructive) { vehicleToDelete = vehicle }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Vehicle options for \(vehicle.nickname.isEmpty ? details : vehicle.nickname)")
                Button("Edit") { vehicleToEdit = vehicle }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GarageTheme.accent)
                    .frame(minWidth: 44, minHeight: 36)
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit \(vehicle.nickname.isEmpty ? details : vehicle.nickname)")
            }
        }
        .padding(16)
        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(isSelected ? GarageTheme.accent.opacity(0.55) : GarageTheme.border.opacity(0.25), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private func delete(_ vehicle: Vehicle) {
        let reminderIDs = vehicle.maintenanceReminders.map { $0.id.uuidString }
        let receiptIDs = vehicle.maintenanceRecords.map(\.id)
        modelContext.delete(vehicle)
        do {
            try modelContext.save()
            ReminderNotificationService.cancel(ids: reminderIDs)
            for id in receiptIDs { try? ReceiptStorage.remove(id: id) }
        } catch {
            modelContext.rollback()
            deleteError = "The vehicle could not be deleted. Please try again."
        }
    }
}

#Preview {
    GarageView()
        .modelContainer(for: [Vehicle.self, MaintenanceRecord.self, MaintenanceReminder.self, ChatConversation.self], inMemory: true)
}
