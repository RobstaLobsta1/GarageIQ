import SwiftUI
import SwiftData

struct ChatView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var colorScheme
    @Query(sort: \Vehicle.dateAdded, order: .reverse) private var vehicles: [Vehicle]
    @Query(sort: \ChatConversation.createdAt, order: .reverse) private var conversations: [ChatConversation]
    @State private var deletionMessageID: UUID?
    @State private var receivedProposal: VehicleProposal?
    @State private var conversation: ChatConversation?
    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var partial = ""
    @State private var pending = ""
    @AppStorage("selectedVehicleID") private var selectedVehicleKey = ""
    @State private var consentedVehicleKey: String?
    @State private var showingConsent = false
    @State private var loadedConversation = false
    @State private var error: String?
    @State private var task: Task<Void, Never>?
    @State private var busy = false

    private var selectedVehicle: Vehicle? { vehicles.first { $0.id.uuidString == selectedVehicleKey } }
    private var selectedVehicleName: String {
        selectedVehicle.map { $0.nickname.isEmpty ? "\($0.year) \($0.make) \($0.model)" : $0.nickname } ?? "Choose vehicle"
    }
    private var canSend: Bool {
        canContinueConversation && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private let emptyContextID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    private var currentContextID: UUID { selectedVehicle?.id ?? emptyContextID }
    private var canContinueConversation: Bool {
        guard let conversation else { return true }
        return conversation.vehicleID == currentContextID && !(loadedConversation && conversation.vehicleID == emptyContextID)
    }

    var body: some View {
        VStack(spacing: 0) {
            contextBar
            if !canContinueConversation {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle")
                    Text("This conversation belongs to another vehicle or an earlier version. Start a new conversation to continue.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            }
            conversationMessages
            messageInput
        }
        .scrollContentBackground(.hidden)
        .background(GarageTheme.background)
        .toolbarBackground(GarageTheme.chrome, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationTitle("Assistant")
        .appearanceSettings()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button("Analyze selected vehicle") { draft = "Analyze the maintenance records for my selected vehicle. What needs attention, and what information is missing?" }
                Button("Review driving estimate") { draft = "Help me review this vehicle’s driving estimate. Ask about my routine and explain a plausible weekly mileage range before suggesting changes." }
            } label: { Label("Analyze", systemImage: "sparkles") }
            .disabled(busy || !draft.isEmpty)
        }
        .alert("Delete vehicle and its history?", isPresented: Binding(get: { deletionMessageID != nil }, set: { if !$0 { deletionMessageID = nil } })) {
            Button("Delete vehicle", role: .destructive) {
                if let id = deletionMessageID { resolve(id, save: true) }
                deletionMessageID = nil
            }
            Button("Cancel", role: .cancel) { deletionMessageID = nil }
        } message: {
            Text("This permanently removes the vehicle, its maintenance records and scheduled maintenance. Chat history is kept.")
        }
        .alert("Share with GarageIQ Assistant?", isPresented: $showingConsent) {
            Button("Cancel", role: .cancel) { }
            Button("Share and Send") {
                consentedVehicleKey = selectedVehicleKey
                task = Task { await send() }
            }
        } message: {
            Text("This and later messages in this conversation, including past proposal details, are sent with the selected vehicle's specifications, mileage, driving profile, service dates, reminders, and aggregate maintenance spending totals (if a vehicle is selected) to the GarageIQ backend and OpenAI. Saved VIN, license plate, shop, individual costs, and notes are excluded from the vehicle snapshot, but may be shared if typed or included in earlier proposals. Consent lasts until you change vehicles or leave this screen.")
        }
        .onAppear {
            if !vehicles.contains(where: { $0.id.uuidString == selectedVehicleKey }) {
                selectedVehicleKey = vehicles.first?.id.uuidString ?? ""
            }
        }
        .onChange(of: vehicles.map(\.id)) { _, _ in
            if !vehicles.contains(where: { $0.id.uuidString == selectedVehicleKey }) {
                selectedVehicleKey = vehicles.first?.id.uuidString ?? ""
            }
        }
        .onChange(of: selectedVehicleKey) { _, _ in
            task?.cancel()
            consentedVehicleKey = nil
            conversation = nil; loadedConversation = false; messages = []; partial = ""; error = nil
        }
        .onDisappear { task?.cancel(); consentedVehicleKey = nil }
    }

    private var contextBar: some View {
        HStack(spacing: 10) {
            if vehicles.isEmpty {
                Label("Your garage", systemImage: "car.side")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            } else {
                Menu {
                    ForEach(vehicles) { vehicle in
                        let name = vehicle.nickname.isEmpty ? "\(vehicle.year) \(vehicle.make) \(vehicle.model)" : vehicle.nickname
                        Button {
                            selectedVehicleKey = vehicle.id.uuidString
                        } label: {
                            if selectedVehicleKey == vehicle.id.uuidString { Label(name, systemImage: "checkmark") }
                            else { Text(name) }
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "car.side.fill")
                            .foregroundStyle(GarageTheme.accent)
                        Text(selectedVehicleName)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(GarageTheme.surface, in: Capsule())
                }
                .accessibilityLabel("Selected vehicle")
                .accessibilityValue(selectedVehicleName)
                .disabled(busy)
            }
            Spacer(minLength: 8)
            Menu {
                Button("New conversation", systemImage: "square.and.pencil") {
                    consentedVehicleKey = nil
                    conversation = nil
                    loadedConversation = false
                    messages = []
                    error = nil
                    partial = ""
                }
                if !conversations.isEmpty {
                    Section("Saved conversations") {
                        ForEach(conversations) { chat in
                            Button(chat.title) { load(chat) }
                        }
                    }
                }
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(GarageTheme.surface, in: Circle())
            }
            .accessibilityLabel("Conversations")
            .disabled(busy)
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var messageInput: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Ask about your vehicle", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .frame(minHeight: 48)
                    .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 22))
                    .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(GarageTheme.border.opacity(0.35)))
                    .disabled(busy)
                if busy {
                    Button { task?.cancel() } label: {
                        Image(systemName: "stop.fill")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel("Stop response")
                    .buttonStyle(.bordered)
                    .clipShape(Circle())
                } else {
                    Button(action: requestSend) {
                        Image(systemName: "arrow.up")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                            .frame(width: 48, height: 48)
                            .background(GarageTheme.accent, in: Circle())
                    }
                    .accessibilityLabel("Send message")
                    .buttonStyle(.plain)
                    .opacity(canSend ? 1 : 0.45)
                    .disabled(!canSend)
                }
            }
            Text("General guidance only. Consult a qualified technician for safety concerns.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(GarageTheme.background)
    }

    private var conversationMessages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if messages.isEmpty && !busy { welcome }
                    ForEach(messages) { message in
                        bubble(message.content, user: message.role == "user")
                        if let proposal = message.proposal { proposalCard(proposal, message: message) }
                    }
                    if busy {
                        bubble(pending, user: true)
                        if partial.isEmpty {
                            HStack(spacing: 10) {
                                ProgressView().controlSize(.small)
                                Text("Thinking about your garage…").foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                            .padding(.vertical, 8)
                            .accessibilityLabel("Assistant is replying")
                        } else {
                            bubble(partial, user: false)
                        }
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(.red)
                            .accessibilityLabel(error)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: partial) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: messages.count) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "sparkles")
                .font(.title2.weight(.medium))
                .foregroundStyle(GarageTheme.accent)
                .frame(width: 52, height: 52)
                .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 17))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 7) {
                Text("How can I help?")
                    .font(.title2.weight(.semibold))
                Text("Ask about maintenance, explore your history, or plan your next service.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                suggestion("What should I service soon?", icon: "wrench.and.screwdriver")
                suggestion("When was my last oil change?", icon: "clock.arrow.circlepath")
            }
        }
        .padding(.top, 22)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func suggestion(_ title: String, icon: String) -> some View {
        Button { draft = title } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(GarageTheme.accent)
                Text(title).foregroundStyle(.primary)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.left").font(.caption).foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(busy || !canContinueConversation || !draft.isEmpty)
    }

    private func requestSend() {
        guard !busy, canContinueConversation else { return }
        if consentedVehicleKey == selectedVehicleKey { task = Task { await send() } }
        else { showingConsent = true }
    }

    private func proposalCard(_ proposal: VehicleProposal, message: ChatMessage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("SUGGESTED ACTION", systemImage: "sparkles")
                .font(.caption2.weight(.bold))
                .tracking(0.8)
                .foregroundStyle(GarageTheme.accent)
            Text(proposal.operation == "record" ? "Record completed service" : proposal.operation == "schedule" ? "Schedule maintenance" : (proposal.operation == "delete" ? "Delete vehicle" : (proposal.operation == "add" ? "Add vehicle" : "Update vehicle"))).font(.headline)
            if let target = message.proposalTarget {
                Text(target)
            } else if let vehicle = vehicles.first(where: { $0.id.uuidString == proposal.vehicleID }) {
                Text("\(vehicle.nickname.isEmpty ? vehicle.make : vehicle.nickname) · \(String(vehicle.year)) \(vehicle.make) \(vehicle.model)")
            }
            if proposal.operation == "delete" {
                Text("Permanently removes this vehicle, its maintenance records and scheduled maintenance.").foregroundStyle(.red)
            }
            if proposal.operation == "update", let mileage = proposal.currentMileage,
               let vehicle = vehicles.first(where: { $0.id.uuidString == proposal.vehicleID }),
               mileage < vehicle.currentMileage {
                Text("Odometer correction: this lowers the confirmed reading. Confirm only if the existing reading is inaccurate.")
                    .font(.caption).foregroundStyle(.orange)
            }
            if proposal.operation == "schedule" {
                Text("Saved in GarageIQ; phone notifications are not enabled. If both deadlines are set, whichever comes first applies.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(proposal.fields, id: \.0) { field in
                HStack(alignment: .top, spacing: 12) {
                    Text(field.0).foregroundStyle(.secondary)
                    Spacer(minLength: 10)
                    Text(field.1).multilineTextAlignment(.trailing)
                }
                .font(.subheadline)
            }
            if message.proposalStatus == "pending" {
                if proposal.needsRequiredDrivingProfile {
                    Text("Reply in chat with your driving routine. GarageIQ will build the profile for you.")
                        .font(.caption).foregroundStyle(.orange)
                } else if !proposal.isValid {
                    Text("This proposal is incomplete. Ask the assistant to correct the missing vehicle details.")
                        .font(.caption).foregroundStyle(.orange)
                }
                HStack {
                    if proposal.operation == "delete" {
                        Button("Delete vehicle…", role: .destructive) { deletionMessageID = message.id }.buttonStyle(.bordered)
                    } else {
                        Button(proposal.operation == "record" ? "Save service" : proposal.operation == "schedule" ? "Save schedule" : "Save vehicle") { resolve(message.id, save: true) }
                            .buttonStyle(GaragePrimaryButtonStyle())
                            .disabled(!proposal.isValid)
                    }
                    Button("Dismiss") { resolve(message.id, save: false) }.buttonStyle(.bordered)
                }.disabled(busy || !canContinueConversation)
            } else {
                Text(message.proposalStatus == "saved"
                     ? (proposal.operation == "delete" ? "Vehicle deleted" : (proposal.operation == "record" ? "Service saved" : proposal.operation == "schedule" ? "Schedule saved" : "Saved to your garage"))
                     : (message.proposalStatus == "continued" ? "Continued in chat" : "Dismissed"))
                    .font(.caption)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GarageTheme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(GarageTheme.border.opacity(0.35), lineWidth: 1))
    }

    private func fingerprint(_ vehicle: Vehicle) -> String {
        // Detect edits made after a proposal was generated, including after relaunch.
        let values = [vehicle.nickname, String(vehicle.year), vehicle.make, vehicle.model, vehicle.trim,
                      String(vehicle.currentMileage), vehicle.vin ?? "", vehicle.licensePlate ?? "",
                      vehicle.drivingPurpose ?? "", vehicle.drivingPeriod ?? "", vehicle.estimatedMilesPerPeriod.map(String.init) ?? "",
                      vehicle.drivingHistoryStartDate.map { ISO8601DateFormatter().string(from: $0) } ?? "",
                      vehicle.odometerHistoryData?.base64EncodedString() ?? ""]
        return (try? JSONEncoder().encode(values).base64EncodedString()) ?? ""
    }

    @MainActor private func resolve(_ messageID: UUID, save: Bool) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }),
              messages[index].proposalStatus == "pending", let proposal = messages[index].proposal,
              let conversation else { return }
        var deletedReminderIDs: [String] = []
        var deletedRecordIDs: [UUID] = []
        var vehicleToRefresh: Vehicle?
        do {
            if save {
                guard proposal.isValid else { throw changeError("This proposal is invalid. Ask the assistant to correct it.") }
                let vehicle: Vehicle
                if proposal.operation == "add" {
                    vehicle = Vehicle(year: proposal.year!, make: proposal.make!, model: proposal.model!, currentMileage: proposal.currentMileage!)
                    context.insert(vehicle)
                } else {
                    guard let existing = vehicles.first(where: { $0.id.uuidString == proposal.vehicleID }),
                          messages[index].vehicleBaseline == fingerprint(existing) else {
                        throw changeError("This vehicle changed or was removed. Ask for a fresh proposal before saving.")
                    }
                    vehicle = existing
                }
                if proposal.operation == "record" {
                    let record = MaintenanceRecord(vehicle: vehicle,
                        serviceType: proposal.serviceTitle!.trimmingCharacters(in: .whitespacesAndNewlines),
                        date: proposal.recordedDate!, mileage: proposal.serviceMileage!,
                        cost: proposal.serviceCost.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) },
                        shopName: (proposal.shopName ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                        notes: (proposal.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
                    context.insert(record)
                } else if proposal.operation == "schedule" {
                    let reminder = MaintenanceReminder(vehicle: vehicle, title: proposal.serviceTitle!.trimmingCharacters(in: .whitespacesAndNewlines), dueDate: proposal.scheduledDate, dueMileage: proposal.dueMileage, notes: proposal.notes ?? "")
                    reminder.repeatMonths = proposal.repeatMonths
                    reminder.repeatMiles = proposal.repeatMiles
                    context.insert(reminder)
                } else if proposal.operation == "delete" {
                    deletedReminderIDs = vehicle.maintenanceReminders.map { $0.id.uuidString }
                    deletedRecordIDs = vehicle.maintenanceRecords.map(\.id)
                    context.delete(vehicle)
                } else {
                if let value = proposal.nickname { vehicle.nickname = value }
                if let value = proposal.year { vehicle.year = value }
                if let value = proposal.make { vehicle.make = value.trimmingCharacters(in: .whitespacesAndNewlines) }
                if let value = proposal.model { vehicle.model = value.trimmingCharacters(in: .whitespacesAndNewlines) }
                if let value = proposal.trim { vehicle.trim = value }
                if let value = proposal.vin { vehicle.vin = value }
                if let value = proposal.licensePlate { vehicle.licensePlate = value }
                if proposal.currentMileage != nil || proposal.estimatedMilesPerPeriod != nil || proposal.drivingPeriod != nil {
                    vehicle.estimateStartMileage = proposal.currentMileage ?? vehicle.estimatedMileage()
                    vehicle.estimateStartDate = .now
                }
                if let value = proposal.currentMileage { vehicle.confirmMileage(value) }
                if let acquiredDate = proposal.parsedAcquiredDate, let acquiredMileage = proposal.acquiredMileage {
                    vehicle.addHistoricalMileage(acquiredMileage, at: acquiredDate)
                }
                if let value = proposal.drivingPurpose { vehicle.drivingPurpose = value }
                if let value = proposal.drivingPeriod { vehicle.drivingPeriod = value }
                if let value = proposal.estimatedMilesPerPeriod { vehicle.estimatedMilesPerPeriod = value }
                if proposal.operation == "update" { vehicleToRefresh = vehicle }
            }
            }
            var updated = messages
            updated[index].proposalStatus = save ? "saved" : "dismissed"
            conversation.transcript = try JSONEncoder().encode(updated)
            try context.save()
            ReminderNotificationService.cancel(ids: deletedReminderIDs)
            deletedRecordIDs.forEach { try? ReceiptStorage.remove(id: $0) }
            if let vehicleToRefresh { Task { await ReminderNotificationService.refresh(vehicle: vehicleToRefresh) } }
            messages = updated; error = nil
        } catch {
            context.rollback()
            let nsError = error as NSError
            self.error = nsError.domain == "GarageIQ.Chat" ? nsError.localizedDescription : "Unable to save this change. Please try again."
        }
    }

    private func changeError(_ text: String) -> NSError {
        NSError(domain: "GarageIQ.Chat", code: 5, userInfo: [NSLocalizedDescriptionKey: text])
    }

    private func bubble(_ text: String, user: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            if user { Spacer(minLength: 48) }
            VStack(alignment: .leading, spacing: 5) {
                Text(user ? "You" : "GARAGEIQ")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(user ? Color.secondary : GarageTheme.accent)
                Text(text)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .background(user ? GarageTheme.userBubble : GarageTheme.surface,
                        in: RoundedRectangle(cornerRadius: 19))
            if !user { Spacer(minLength: 25) }
        }
        .frame(maxWidth: .infinity, alignment: user ? .trailing : .leading)
    }

    private func load(_ chat: ChatConversation) {
        consentedVehicleKey = nil
        do { messages = try JSONDecoder().decode([ChatMessage].self, from: chat.transcript); conversation = chat; loadedConversation = true; error = nil }
        catch { self.error = "This conversation could not be loaded." }
    }

    // Calculate exact totals locally; unknown costs never become zero-cost services.
    private func costSummary(for vehicle: Vehicle) -> [String: Any] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM"
        let records = vehicle.maintenanceRecords
        func totals(_ items: [MaintenanceRecord]) -> [String: Any] {
            let total = items.compactMap(\.cost).reduce(Decimal.zero, +)
            return ["recordedTotalUSD": NSDecimalNumber(decimal: total).stringValue,
                    "knownCostCount": items.filter { $0.cost != nil }.count,
                    "missingCostCount": items.filter { $0.cost == nil }.count]
        }
        let months = Dictionary(grouping: records) { formatter.string(from: $0.date) }
        let monthly: [[String: Any]] = months.keys.sorted().map { month in
            var summary = totals(months[month] ?? [])
            summary["month"] = month
            return summary
        }
        var result = totals(records)
        result["monthly"] = monthly
        return result
    }

    @MainActor private func send() async {
        guard !busy else { return }
        guard canContinueConversation else { error = "Start a new conversation for this vehicle."; return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count <= 12000, messages.count < 40 else { error = "Limit messages to 12,000 characters. Start a new chat after 20 exchanges."; return }
        busy = true; receivedProposal = nil; pending = text; partial = ""; error = nil
        defer { busy = false }
        let scopedVehicles = selectedVehicle.map { [$0] } ?? []
        let baselines = Dictionary(uniqueKeysWithValues: scopedVehicles.map { ($0.id.uuidString, fingerprint($0)) })
        let date = ISO8601DateFormatter()
        let garage: [[String: Any]] = scopedVehicles.map { vehicle in [
            "id": vehicle.id.uuidString, "nickname": vehicle.nickname,
            "asOf": date.string(from: .now), "year": vehicle.year, "make": vehicle.make, "model": vehicle.model, "trim": vehicle.trim,
            "confirmedMileage": vehicle.currentMileage, "estimatedMileage": vehicle.estimatedMileage(), "estimated": vehicle.estimatedMilesPerPeriod != nil,
            "drivingUse": vehicle.drivingPurpose ?? "Unknown", "dailyMiles": vehicle.dailyDrivingMiles,
            "adaptiveDailyMiles": vehicle.mileageForecast().dailyMiles as Any? ?? NSNull(),
            "observedDailyMiles": vehicle.mileageForecast().observedDailyMiles as Any? ?? NSNull(),
            "drivingComparison": vehicle.mileageForecast().drivingComparison,
            "odometerReadings": vehicle.odometerReadings.suffix(30).map { ["date": date.string(from: $0.date), "mileage": $0.mileage] as [String: Any] },
            "drivingPeriod": vehicle.drivingPeriod ?? "Unknown", "estimatedMilesPerPeriod": vehicle.estimatedMilesPerPeriod as Any? ?? NSNull(),
            "odometerConfirmedDate": vehicle.odometerConfirmedDate.map { date.string(from: $0) } ?? "Unknown",
            "maintenanceCostSummary": costSummary(for: vehicle),
            "services": vehicle.maintenanceRecords.map { ["service": $0.serviceType, "date": date.string(from: $0.date), "mileage": $0.mileage] as [String: Any] },
            "schedules": vehicle.maintenanceReminders.filter { !$0.completed }.map { ["title": $0.title, "dueDate": $0.dueDate.map { date.string(from: $0) } ?? "Unknown", "dueMileage": $0.dueMileage.map(String.init) ?? "Unknown"] }
        ]
        }
        let localDate = DateFormatter()
        localDate.locale = Locale(identifier: "en_US_POSIX")
        localDate.calendar = Calendar(identifier: .gregorian)
        localDate.dateFormat = "yyyy-MM-dd"
        let localClock = DateFormatter()
        localClock.locale = Locale(identifier: "en_US_POSIX")
        localClock.calendar = Calendar(identifier: .gregorian)
        localClock.timeZone = .current
        localClock.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZZZZZ"
        let snapshot: [String: Any] = ["localDate": localDate.string(from: .now),
            "localDateTime": localClock.string(from: .now), "timeZone": TimeZone.current.identifier,
            "vehicles": garage, "asOf": date.string(from: .now)]
        let continuedMessages = messages.map { message -> ChatMessage in
            guard message.proposalStatus == "pending", message.proposal?.needsRequiredDrivingProfile == true else { return message }
            var continued = message
            continued.proposalStatus = "continued"
            return continued
        }
        let next = continuedMessages + [ChatMessage(role: "user", content: text)]
        do {
            let history = next.map { message -> [String: String] in
                var content = message.content
                if let proposal = message.proposal {
                    content += "\nProposed fields: " + proposal.fields.map { "\($0.0): \($0.1)" }.joined(separator: "; ")
                }
                if let status = message.proposalStatus { content += "\nProposal status: \(status)" }
                return ["role": message.role, "content": content]
            }
            let payload = try JSONSerialization.data(withJSONObject: ["requiresDrivingProfileForNewVehicles": true, "supportsServiceRecords": true, "supportsScheduling": true, "supportsVehicleDeletion": true, "supportsVehicleChanges": true, "vehicleContext": snapshot, "messages": history])
            try await ChatService().stream(payload: payload, onDelta: { partial += $0 }, onProposal: { receivedProposal = $0 })
            try Task.checkCancellation()
            if let proposal = receivedProposal, proposal.needsRequiredDrivingProfile {
                let question = proposal.drivingProfileQuestion
                if !partial.contains(question) { partial += (partial.isEmpty ? "" : "\n\n") + question }
            } else if partial.isEmpty && receivedProposal != nil {
                partial = "Review this proposed change below. It has not been saved yet."
            }
            guard !partial.isEmpty else { throw NSError(domain: "Chat", code: 0, userInfo: [NSLocalizedDescriptionKey: "No reply received. Retry."]) }
            let completed = next + [ChatMessage(role: "assistant", content: partial, proposal: receivedProposal, proposalTarget: receivedProposal.flatMap { p in vehicles.first { $0.id.uuidString == p.vehicleID }.map { "\($0.nickname) \(String($0.year)) \($0.make) \($0.model)" } }, vehicleBaseline: receivedProposal.flatMap { p in p.vehicleID.flatMap { baselines[$0] } }, proposalStatus: receivedProposal == nil ? nil : "pending")]
            let saved = conversation ?? ChatConversation(vehicleID: currentContextID)
            let encoded = try JSONEncoder().encode(completed)
            if conversation == nil { context.insert(saved); saved.title = String(text.prefix(50)) }
            saved.transcript = encoded
            do { try context.save() } catch { context.rollback(); throw error }
            conversation = saved; messages = completed; draft = ""; partial = ""
        } catch {
            self.error = Task.isCancelled ? "Reply stopped. Your message is ready to resend." : GarageIQAPIError.message(for: error)
            partial = ""
        }
    }
}
