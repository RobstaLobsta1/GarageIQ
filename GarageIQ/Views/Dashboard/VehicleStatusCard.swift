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
        if let vehicle {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("YOUR VEHICLE")
                            .font(.caption2.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(.secondary)
                        Menu {
                            ForEach(vehicles) { item in
                                let name = item.nickname.isEmpty ? "\(item.year) \(item.make) \(item.model)" : item.nickname
                                Button {
                                    selectedVehicleID = item.id.uuidString
                                } label: {
                                    if item.id == vehicle.id { Label(name, systemImage: "checkmark") }
                                    else { Text(name) }
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(vehicle.nickname.isEmpty ? "\(vehicle.make) \(vehicle.model)" : vehicle.nickname)
                                    .lineLimit(1)
                                Image(systemName: "chevron.down")
                                    .font(.caption2.weight(.bold))
                            }
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .frame(minHeight: 32, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Selected vehicle, \(vehicle.year) \(vehicle.make) \(vehicle.model)")
                        let details = [String(vehicle.year), vehicle.make, vehicle.model, vehicle.trim]
                            .filter { !$0.isEmpty }.joined(separator: " ")
                        Text(details).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(GarageTheme.accent)
                        .frame(width: 52, height: 52)
                        .background(GarageTheme.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 16))
                        .accessibilityHidden(true)
                }
                Rectangle().fill(GarageTheme.border.opacity(0.35)).frame(height: 1)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CONFIRMED MILEAGE")
                            .font(.caption2.weight(.bold)).tracking(1.0).foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(vehicle.currentMileage.formatted())
                                .font(.system(.largeTitle, design: .rounded, weight: .bold)).monospacedDigit()
                            Text("mi").font(.subheadline).foregroundStyle(.secondary)
                        }
                        if let confirmed = vehicle.odometerConfirmedDate {
                            Text("Updated \(confirmed.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 8)
                    Button("Update", systemImage: "plus") { updating = vehicle }
                        .labelStyle(.titleAndIcon)
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Update mileage")
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(GarageTheme.border.opacity(0.32), lineWidth: 1))
            .sheet(item: $updating) { UpdateOdometerView(vehicle: $0) }
        }
    }
}
