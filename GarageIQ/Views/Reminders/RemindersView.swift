import SwiftUI
import SwiftData

struct RemindersView: View {
    @Query(filter: #Predicate<MaintenanceReminder> { !$0.completed })
    private var reminders: [MaintenanceReminder]
    @Query private var vehicles: [Vehicle]
    @AppStorage("selectedVehicleID") private var selectedVehicleID = ""
    @State private var showingSchedule = false

    private var selectedVehicle: Vehicle? {
        vehicles.first { $0.id.uuidString == selectedVehicleID }
    }

    var body: some View {
        NavigationStack {
            Group {
                if reminders.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            introduction
                            ScheduledMaintenanceList()
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .padding(.bottom, 28)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(GarageTheme.background)
            .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle("Reminders")
            .navigationBarTitleDisplayMode(.inline)
            .appearanceSettings()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add reminder", systemImage: "plus") { showingSchedule = true }
                }
            }
            .sheet(isPresented: $showingSchedule) { ScheduleMaintenanceView(vehicle: selectedVehicle) }
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("YOUR SCHEDULE")
                .font(.caption.weight(.semibold))
                .tracking(1.1)
                .foregroundStyle(GarageTheme.accent)
            Text("Stay ahead of the next service.")
                .font(.title2.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text("\(reminders.count) active reminder\(reminders.count == 1 ? "" : "s") across your garage")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Image(systemName: "bell.badge")
                .font(.system(size: 27, weight: .medium))
                .foregroundStyle(GarageTheme.accent)
                .frame(width: 64, height: 64)
                .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("Nothing on the schedule")
                    .font(.title3.weight(.semibold))
                Text(vehicles.isEmpty
                     ? "Add a vehicle in Garage to start scheduling maintenance."
                     : "Add a reminder and we'll help you keep track of what's next.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !vehicles.isEmpty {
                Button("Add reminder", systemImage: "plus") { showingSchedule = true }
                    .buttonStyle(GaragePrimaryButtonStyle())
                    .tint(GarageTheme.accent)
                    .controlSize(.large)
            }
        }
        .padding(28)
        .frame(maxWidth: 400)
    }
}

#Preview {
    RemindersView()
        .modelContainer(for: [Vehicle.self, MaintenanceRecord.self, MaintenanceReminder.self, ChatConversation.self], inMemory: true)
}
