import SwiftUI
import SwiftData

enum GarageTab: Hashable {
    case home, garage, maintenance, reminders, assistant
}

struct MainTabView: View {
    @State private var selectedTab: GarageTab = .home

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(selectedTab: $selectedTab)
                .tabItem { Label("Home", systemImage: "square.grid.2x2") }
                .tag(GarageTab.home)
            GarageView()
                .tabItem { Label("Garage", systemImage: "car.side") }
                .tag(GarageTab.garage)
            MaintenanceView()
                .tabItem { Label("Service", systemImage: "wrench.and.screwdriver") }
                .tag(GarageTab.maintenance)
            RemindersView()
                .tabItem { Label("Reminders", systemImage: "bell") }
                .tag(GarageTab.reminders)
            NavigationStack { ChatView() }
                .tabItem { Label("Assistant", systemImage: "sparkles") }
                .tag(GarageTab.assistant)
        }
        .tint(GarageTheme.accent)
        .toolbarBackground(GarageTheme.chrome, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: [Vehicle.self, MaintenanceRecord.self, MaintenanceReminder.self, ChatConversation.self], inMemory: true)
}
