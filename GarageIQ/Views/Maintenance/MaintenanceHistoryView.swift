import SwiftUI
import SwiftData
import PhotosUI
import ImageIO
import UIKit

struct MaintenanceHistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var records: [MaintenanceRecord]
    @State private var showingAdd = false
    @State private var recordToEdit: MaintenanceRecord?
    @State private var recordToDelete: MaintenanceRecord?
    @State private var deleteError: String?
    @State private var search = ""
    @State private var category = "All services"
    let vehicle: Vehicle

    init(vehicle: Vehicle) {
        self.vehicle = vehicle
        let vehicleID = vehicle.id
        _records = Query(filter: #Predicate<MaintenanceRecord> { $0.vehicle?.id == vehicleID },
                         sort: [SortDescriptor(\MaintenanceRecord.date, order: .reverse)])
    }

    private var categories: [String] {
        Array(Set(records.map(\.serviceType))).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var visibleRecords: [MaintenanceRecord] {
        records.filter { record in
            let matchesCategory = category == "All services" || record.serviceType == category
            let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = query.isEmpty || [record.serviceType, record.shopName, record.notes]
                .contains { $0.localizedCaseInsensitiveContains(query) }
            return matchesCategory && matchesSearch
        }
    }

    var body: some View {
        List {
            if !records.isEmpty {
                Section {
                    ForEach(visibleRecords) { record in
                        NavigationLink {
                            MaintenanceRecordDetailView(vehicle: vehicle, record: record)
                        } label: {
                            serviceRow(record)
                        }
                        .listRowBackground(GarageTheme.surface)
                        .listRowSeparatorTint(GarageTheme.border.opacity(0.25))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button("Delete", role: .destructive) { recordToDelete = record }
                            Button("Edit") { recordToEdit = record }.tint(GarageTheme.accent)
                        }
                    }
                } header: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Service history").font(.headline).foregroundStyle(.primary)
                            Text("\(records.count) recorded service\(records.count == 1 ? "" : "s")")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Menu {
                            Picker("Service type", selection: $category) {
                                Text("All services").tag("All services")
                                ForEach(categories, id: \.self) { Text($0).tag($0) }
                            }
                        } label: {
                            Label(category == "All services" ? "Filter" : category, systemImage: "line.3.horizontal.decrease.circle")
                                .font(.subheadline.weight(.medium))
                        }
                        .accessibilityLabel("Filter by service type")
                        .accessibilityValue(category)
                    }
                    .textCase(nil)
                    .padding(.vertical, 4)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .searchable(text: $search, prompt: "Search services, shops, and notes")
        .onChange(of: categories) { _, updated in
            if category != "All services" && !updated.contains(category) { category = "All services" }
        }
        .overlay {
            if records.isEmpty {
                ContentUnavailableView {
                    Label("No Maintenance Yet", systemImage: "wrench.and.screwdriver")
                } description: {
                    Text("Add a service to start building this vehicle’s history.")
                } actions: {
                    Button("Add Service") { showingAdd = true }.buttonStyle(GaragePrimaryButtonStyle())
                }
            } else if visibleRecords.isEmpty {
                ContentUnavailableView {
                    Label("No Matching Services", systemImage: "magnifyingglass")
                } description: {
                    Text("Try a different search or service filter.")
                } actions: {
                    Button("Clear Filters") { search = ""; category = "All services" }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Service", systemImage: "plus") { showingAdd = true }
            }
        }
        .sheet(isPresented: $showingAdd) { AddMaintenanceRecordView(vehicle: vehicle) }
        .sheet(item: $recordToEdit) { AddMaintenanceRecordView(vehicle: vehicle, record: $0) }
        .confirmationDialog("Delete this service record?", isPresented: Binding(
            get: { recordToDelete != nil }, set: { if !$0 { recordToDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete Record", role: .destructive) {
                if let record = recordToDelete { delete(record) }
                recordToDelete = nil
            }
            Button("Cancel", role: .cancel) { recordToDelete = nil }
        } message: { Text("This removes only this maintenance record.") }
        .alert("Could Not Delete Service", isPresented: Binding(
            get: { deleteError != nil }, set: { if !$0 { deleteError = nil } }
        )) {
            Button("OK", role: .cancel) { deleteError = nil }
        } message: { Text(deleteError ?? "Please try again.") }
    }

    private func serviceRow(_ record: MaintenanceRecord) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "wrench.and.screwdriver")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GarageTheme.accent)
                .frame(width: 40, height: 40)
                .background(GarageTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(record.serviceType).font(.headline).foregroundStyle(.primary)
                Text("\(record.date.formatted(date: .abbreviated, time: .omitted)) · \(record.mileage.formatted()) mi")
                    .font(.subheadline).foregroundStyle(.secondary)
                if !record.shopName.isEmpty {
                    Text(record.shopName).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            if let cost = record.cost {
                Text(cost.formatted(.currency(code: "USD")))
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(.primary)
            }
        }
        .padding(.vertical, 7)
    }

    private func delete(_ record: MaintenanceRecord) {
        let receiptID = record.id
        modelContext.delete(record)
        do {
            try modelContext.save()
            try? ReceiptStorage.remove(id: receiptID)
            Task { await ReminderNotificationService.refresh(vehicle: vehicle) }
        } catch {
            modelContext.rollback()
            deleteError = "The record could not be deleted. Please try again."
        }
    }
}

private struct MaintenanceRecordDetailView: View {
    let vehicle: Vehicle
    let record: MaintenanceRecord
    @State private var editing = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var receipt: UIImage?
    @State private var receiptError: String?
    @State private var processing = false

    var body: some View {
        Form {
            Section("Service") {
                LabeledContent("Type", value: record.serviceType)
                LabeledContent("Date", value: record.date.formatted(date: .abbreviated, time: .omitted))
                LabeledContent("Mileage", value: "\(record.mileage.formatted()) miles")
                if let cost = record.cost {
                    LabeledContent("Cost") { Text(cost.formatted(.currency(code: "USD"))) }
                } else { LabeledContent("Cost", value: "Not recorded") }
                if !record.shopName.isEmpty { LabeledContent("Shop", value: record.shopName) }
            }
            if !record.notes.isEmpty { Section("Notes") { Text(record.notes) } }
            Section {
                if let receipt {
                    Image(uiImage: receipt)
                        .resizable().scaledToFit()
                        .frame(maxHeight: 250)
                        .accessibilityLabel("Attached receipt")
                } else {
                    Text("No receipt attached.").foregroundStyle(.secondary)
                }
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label(receipt == nil ? "Add receipt" : "Replace receipt", systemImage: "photo")
                }.disabled(processing)
                if processing { ProgressView("Saving receipt…") }
                if receipt != nil {
                    Button("Remove receipt", role: .destructive) {
                        do { try ReceiptStorage.remove(id: record.id); receipt = nil }
                        catch { receiptError = "The receipt could not be removed. Please try again." }
                    }.disabled(processing)
                }
            } header: { Text("Receipt") } footer: {
                Text("Receipts are stored on this device and are not sent to the assistant.")
            }
        }
        .onAppear { receipt = ReceiptStorage.load(id: record.id) }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            processing = true
            Task {
                defer { processing = false; pickerItem = nil }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        receiptError = "The selected image could not be opened."; return
                    }
                    let compressed = await Task.detached(priority: .utility) {
                        ReceiptStorage.compressedImage(data)
                    }.value
                    guard let compressed else { receiptError = "The selected image could not be opened."; return }
                    try ReceiptStorage.save(compressed, id: record.id)
                    receipt = UIImage(data: compressed)
                } catch {
                    receiptError = "The receipt could not be saved. Please try again."
                }
            }
        }
        .alert("Receipt", isPresented: Binding(get: { receiptError != nil }, set: { if !$0 { receiptError = nil } })) {
            Button("OK", role: .cancel) { receiptError = nil }
        } message: { Text(receiptError ?? "") }
        .navigationTitle("Service Details")
        .toolbar { Button("Edit") { editing = true } }
        .sheet(isPresented: $editing) { AddMaintenanceRecordView(vehicle: vehicle, record: record) }
    }
}


/// Local receipt files are keyed by record UUID, avoiding a SwiftData schema migration.
enum ReceiptStorage {
    private static func fileURL(id: UUID) throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let directory = base.appendingPathComponent("Receipts", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(id.uuidString).appendingPathExtension("jpg")
    }

    static func compressedImage(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1600]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.75)
    }

    static func save(_ data: Data, id: UUID) throws {
        try data.write(to: fileURL(id: id), options: .atomic)
    }

    static func load(id: UUID) -> UIImage? {
        guard let url = try? fileURL(id: id), let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func remove(id: UUID) throws {
        let url = try fileURL(id: id)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
