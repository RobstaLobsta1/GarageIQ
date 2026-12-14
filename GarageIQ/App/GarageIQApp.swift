import SwiftUI
import SwiftData

@main
struct GarageIQApp: App {
    @AppStorage("appearancePreference") private var appearance = "dark"
    private let container: ModelContainer?

    private var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    init() {
        do {
            let schema = Schema(versionedSchema: GarageIQSchemaV1.self)
            container = try ModelContainer(for: schema, migrationPlan: GarageIQMigrationPlan.self)
        } catch {
            // Never replace or delete an existing store when it cannot be opened.
            container = nil
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                StartupView()
                    .modelContainer(container)
                    .preferredColorScheme(colorScheme)
            } else {
                ContentUnavailableView {
                    Label("GarageIQ Could Not Open Your Data", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text("Your saved data has not been removed. Close and reopen the app. If the problem continues, contact the developer before reinstalling.")
                }
            }
        }
    }
}
