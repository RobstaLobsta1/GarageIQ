import SwiftUI
import SwiftData

struct AssistantView: View {
    @Environment(\.modelContext) private var context
    @Query private var vehicles: [Vehicle]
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
        Form {
            if vehicles.isEmpty {
                Section { Text("Add a vehicle to get maintenance recommendations.").foregroundStyle(.secondary) }
            }
            Section("Vehicle") {
                Picker("Analyze", selection: $selectedID) {
                    Text("Choose vehicle").tag(Optional<UUID>.none)
                    ForEach(vehicles) { vehicle in
                        Text("\(String(vehicle.year)) \(vehicle.make) \(vehicle.model)").tag(Optional(vehicle.id))
                    }
                }
                .disabled(busy)
            }
            Section("Driving routine") {
                TextField("Round-trip distance, days per week, work driving, errands and weekend trips", text: $routine, axis: .vertical)
                    .lineLimit(4...8)
                    .disabled(busy)
            }
            Section {
                Button(busy ? "Analyzing…" : "Analyze My Vehicle") { showingConsent = true }
                    .disabled(busy || selectedID == nil)
                if busy { ProgressView() }
            } footer: {
                Text("Sends vehicle specifications, confirmed/estimated mileage, driving profile, service dates/types/mileages, scheduled deadlines, and the routine you enter to your backend and OpenAI. VIN, license plate, shop, costs and saved notes are excluded. Don't enter identifying details in your routine.")
            }
            if let error { Section { Text(error).foregroundStyle(.red) } }
            if result == nil && !busy && error == nil {
                Section { Text("Analyze your vehicle to get maintenance recommendations.").foregroundStyle(.secondary) }
            }
            if let result {
                Section("Maintenance record assessment") {
                    Text(result.assessment).font(.headline)
                    Text(result.explanation)
                    Text("This is an assessment of recorded maintenance, not a mechanical diagnosis or assurance that the vehicle is safe to drive.").font(.caption).foregroundStyle(.secondary)
                }
                items("Recommended soon", result.recommendedSoon)
                items("Consider checking", result.considerations)
                items("History observations", result.observations)
                items("Missing information", result.missingInformation)
                items("Driving assumptions", result.drivingAssumptions)
                if let low = result.weeklyMilesLow, let high = result.weeklyMilesHigh, low >= 0, high >= low, high <= 100000 {
                    Section("Suggested driving estimate") {
                        Text("\(low)–\(high) miles per week")
                        Text("About \(Int(Double(low) * 30.4375 / 7))–\(Int(Double(high) * 30.4375 / 7)) miles per month")
                        Button(applied ? "Estimate applied" : "Use midpoint: \(low + (high - low) / 2) miles/week") { apply(low + (high - low) / 2) }
                            .disabled(applied || analyzedVehicleID != selectedID)
                        Text("You can adjust this estimate in Garage.").font(.caption)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(GarageTheme.background)
        .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationTitle("GarageIQ Assistant")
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

    @ViewBuilder private func items(_ title: String, _ values: [String]) -> some View {
        if !values.isEmpty { Section(title) { ForEach(Array(values.enumerated()), id: \.offset) { Text($0.element) } } }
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
