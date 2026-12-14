import SwiftUI
import SwiftData

struct MaintenanceView: View {
    @Query(sort: \Vehicle.dateAdded, order: .reverse) private var vehicles: [Vehicle]
    @AppStorage("selectedVehicleID") private var selectedVehicleID = ""
    @State private var showingAddVehicle = false

    private var selectedVehicle: Vehicle? {
        vehicles.first(where: { $0.id.uuidString == selectedVehicleID }) ?? vehicles.first
    }

    var body: some View {
        NavigationStack {
            Group {
                if let vehicle = selectedVehicle {
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            Image(systemName: "car.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(GarageTheme.accent)
                                .frame(width: 40, height: 40)
                                .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Service history for")
                                    .font(.caption).foregroundStyle(.secondary)
                                Picker("Vehicle", selection: Binding(
                                    get: { vehicle.id },
                                    set: { selectedVehicleID = $0.uuidString }
                                )) {
                                    ForEach(vehicles) { item in
                                        Text(item.nickname.isEmpty ? "\(String(item.year)) \(item.make) \(item.model)" : item.nickname)
                                            .tag(item.id)
                                    }
                                }
                                .pickerStyle(.menu)
                                .labelsHidden()
                                .font(.headline)
                                .accessibilityLabel("Choose vehicle for maintenance history")
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        MaintenanceHistoryView(vehicle: vehicle)
                            .id(vehicle.id)
                    }
                } else {
                    ContentUnavailableView {
                        Label("Add a Vehicle First", systemImage: "car")
                    } description: {
                        Text("Add a vehicle to start recording maintenance.")
                    } actions: {
                        Button("Add Vehicle") { showingAddVehicle = true }
                            .buttonStyle(GaragePrimaryButtonStyle())
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(GarageTheme.background)
            .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle("Maintenance")
            .appearanceSettings()
            .sheet(isPresented: $showingAddVehicle) { AddVehicleView() }
        }
    }
}

#Preview {
    MaintenanceView()
        .modelContainer(for: [Vehicle.self, MaintenanceRecord.self, MaintenanceReminder.self, ChatConversation.self], inMemory: true)
}
