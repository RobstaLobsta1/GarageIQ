import SwiftUI

struct VehicleStatusCard: View {
    let vehicles: [Vehicle]
    @Binding var selectedVehicleID: String
    let now: Date
    @State private var updating: Vehicle?

    private var vehicle: Vehicle? {
        vehicles.first { $0.id.uuidString == selectedVehicleID } ?? vehicles.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Vehicle status", systemImage: "car.fill").font(.headline)
            if let vehicle {
                Picker("Vehicle", selection: Binding(
                    get: { vehicle.id.uuidString },
                    set: { selectedVehicleID = $0 }
                )) {
                    ForEach(vehicles) { item in
                        Text(item.nickname.isEmpty ? "\(item.year) \(item.make) \(item.model)" : item.nickname)
                            .tag(item.id.uuidString)
                    }
                }
                let details = [String(vehicle.year), vehicle.make, vehicle.model, vehicle.trim]
                    .filter { !$0.isEmpty }.joined(separator: " ")
                Text(details).font(.subheadline).foregroundStyle(.secondary)
                Text("\(vehicle.currentMileage.formatted()) miles")
                    .font(.title2).bold().monospacedDigit()
                if let confirmed = vehicle.odometerConfirmedDate {
                    Text("Confirmed \(confirmed.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button("Update mileage", systemImage: "gauge.with.dots.needle.50percent") { updating = vehicle }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
        .sheet(item: $updating) { UpdateOdometerView(vehicle: $0) }
    }
}
