import SwiftUI
import SwiftData

struct AssistantView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Vehicle.dateAdded, order: .reverse) private var vehicles: [Vehicle]
    @State private var selectedID: UUID?
    @AppStorage("selectedVehicleID") private var selectedVehicleKey = ""
    @State private var showingConsent = false
    @State private var routine = ""
    @State private var result: VehicleAnalysis?
    @State private var analyzedVehicleID: UUID?
    @State private var error: String?
    @State private var busy = false
    @State private var applied = false

    init(initialVehicleID: UUID? = nil) {
        _selectedID = State(initialValue: initialVehicleID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                intro
                if vehicles.isEmpty {
                    Label("Add a vehicle to get maintenance recommendations.", systemImage: "car.side")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
                }
                vehicleCard
                if let error {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let result {
                    resultContent(result)
                } else if !busy && error == nil {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.title3)
                            .foregroundStyle(GarageTheme.accent)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("A clearer picture starts here")
                                .font(.subheadline.weight(.semibold))
                            Text("Analyze your vehicle to see recommendations based on your saved history.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(GarageTheme.background)
        .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationTitle("Vehicle analysis")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if selectedID == nil { selectedID = UUID(uuidString: selectedVehicleKey) ?? vehicles.first?.id }
            if !vehicles.contains(where: { $0.id == selectedID }) { selectedID = vehicles.first?.id }
        }
        .onChange(of: selectedID) { _, id in
            selectedVehicleKey = id?.uuidString ?? ""
            result = nil; applied = false; error = nil
        }
        .alert("Share vehicle information?", isPresented: $showingConsent) {
            Button("Cancel", role: .cancel) { }
            Button("Share and Analyze") { busy = true; Task { await analyze() } }
        } message: {
            Text("GarageIQ will send the selected vehicle's specifications, mileage, driving profile, service history, reminders, and any routine you entered to the GarageIQ backend and OpenAI. VIN, license plate, costs, shops, and saved notes are excluded.")
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("GARAGEIQ ASSISTANT", systemImage: "sparkles")
                .font(.caption.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(GarageTheme.accent)
            Text("Understand your maintenance.")
                .font(.title2.weight(.semibold))
            Text("Review your service history and get guidance for what comes next.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private var vehicleCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("YOUR VEHICLE")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Picker("Vehicle", selection: $selectedID) {
                    Text("Choose vehicle").tag(Optional<UUID>.none)
                    ForEach(vehicles) { vehicle in
                        Text("\(String(vehicle.year)) \(vehicle.make) \(vehicle.model)").tag(Optional(vehicle.id))
                    }
                }
                .tint(.primary)
                .disabled(busy)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            Divider().overlay(GarageTheme.border.opacity(0.2))
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Driving routine").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("Optional").font(.caption).foregroundStyle(.secondary)
                }
                TextField("Tell us about your typical driving", text: $routine, axis: .vertical)
                    .lineLimit(3...6)
                    .padding(12)
                    .background(GarageTheme.background, in: RoundedRectangle(cornerRadius: 14))
                    .disabled(busy)
                Text("Add details like commute distance or weekly trips for more tailored guidance.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                showingConsent = true
            } label: {
                HStack(spacing: 9) {
                    if busy { ProgressView().tint(.primary) }
                    else { Image(systemName: "sparkles") }
                    Text(busy ? "Analyzing your vehicle…" : "Analyze my vehicle")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(GaragePrimaryButtonStyle())
            .disabled(busy || selectedID == nil)
            Text("You’ll review what is shared before analysis.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    @ViewBuilder private func resultContent(_ result: VehicleAnalysis) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("YOUR ANALYSIS")
                .font(.caption2.weight(.bold))
                .tracking(0.8)
                .foregroundStyle(GarageTheme.accent)
            Text(result.assessment).font(.headline)
            Text(result.explanation).font(.subheadline)
            Text("Based on recorded maintenance, not a mechanical diagnosis or assurance of roadworthiness.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
        items("Recommended soon", result.recommendedSoon, icon: "calendar.badge.clock")
        items("Consider checking", result.considerations, icon: "checklist")
        items("History observations", result.observations, icon: "clock.arrow.circlepath")
        items("Missing information", result.missingInformation, icon: "questionmark.circle")
        items("Driving assumptions", result.drivingAssumptions, icon: "road.lanes")
        if let low = result.weeklyMilesLow, let high = result.weeklyMilesHigh, low >= 0, high >= low, high <= 100000 {
            VStack(alignment: .leading, spacing: 10) {
                Label("Suggested driving estimate", systemImage: "gauge.with.dots.needle.50percent")
                    .font(.headline)
                Text("\(low)–\(high) miles per week").font(.title3.weight(.semibold))
                Text("About \(Int(Double(low) * 30.4375 / 7))–\(Int(Double(high) * 30.4375 / 7)) miles per month")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button(applied ? "Estimate applied" : "Use midpoint: \(low + (high - low) / 2) miles/week") { apply(low + (high - low) / 2) }
                    .buttonStyle(.bordered)
                    .disabled(applied || analyzedVehicleID != selectedID)
                Text("You can adjust this estimate in Garage.").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    @ViewBuilder private func items(_ title: String, _ values: [String], icon: String) -> some View {
        if !values.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Label(title, systemImage: icon).font(.headline)
                ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 5))
                            .foregroundStyle(GarageTheme.accent)
                            .accessibilityHidden(true)
                        Text(value).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    @MainActor private func analyze() async {
        defer { busy = false }
        guard let vehicle = vehicles.first(where: { $0.id == selectedID }) else { error = "Choose a vehicle to analyze."; return }
        guard routine.count <= 4000, vehicle.maintenanceRecords.count <= 200 else { error = "Limit the routine to 4,000 characters and history to 200 records for this version."; return }
        result = nil; error = nil; applied = false
        let now = Date.now
        let formatter = ISO8601DateFormatter()
        let localClock = DateFormatter()
        localClock.locale = Locale(identifier: "en_US_POSIX")
        localClock.timeZone = .current
        localClock.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZZZZZ"
        let payload: [String: Any] = [
            "asOf": formatter.string(from: now), "localDateTime": localClock.string(from: now),
            "timeZone": TimeZone.current.identifier, "routine": routine,
            "vehicle": ["year": vehicle.year, "make": vehicle.make, "model": vehicle.model, "trim": vehicle.trim,
                        "confirmedMileage": vehicle.currentMileage, "estimatedMileage": vehicle.estimatedMileage(at: now),
                        "estimatesEnabled": vehicle.estimatedMilesPerPeriod != nil,
                        "use": vehicle.drivingPurpose ?? "Unknown", "weeklyMiles": vehicle.dailyDrivingMiles * 7,
                        "adaptiveDailyMiles": vehicle.mileageForecast(at: now).dailyMiles as Any? ?? NSNull(),
                        "drivingComparison": vehicle.mileageForecast(at: now).drivingComparison] as [String: Any],
            "records": vehicle.maintenanceRecords.map { ["serviceType": $0.serviceType, "date": formatter.string(from: $0.date), "mileage": $0.mileage] as [String: Any] },
            "schedules": vehicle.maintenanceReminders.filter { !$0.completed }.map { ["title": $0.title, "dueDate": $0.dueDate.map { formatter.string(from: $0) } ?? "Unknown", "dueMileage": $0.dueMileage.map(String.init) ?? "Unknown"] }
        ]
        do {
            let data = try JSONSerialization.data(withJSONObject: payload)
            result = try await BackendAIService().analyze(payload: data)
            analyzedVehicleID = vehicle.id
        } catch { self.error = GarageIQAPIError.message(for: error) }
    }

    private func apply(_ miles: Int) {
        guard let vehicle = vehicles.first(where: { $0.id == analyzedVehicleID }), analyzedVehicleID == selectedID else { return }
        var form = VehicleFormData(vehicle: vehicle)
        form.drivingPeriod = "Weekly"; form.drivingMiles = String(miles)
        guard form.validationErrors.isEmpty else { error = form.validationErrors.joined(separator: " "); return }
        form.apply(to: vehicle)
        do {
            try context.save()
            applied = true
            Task { await ReminderNotificationService.refresh(vehicle: vehicle) }
        } catch { context.rollback(); self.error = "Unable to save the driving estimate. Please try again." }
    }
}
