import SwiftUI

@main
struct PerkPilotApp: App {
    @StateObject private var store = PerkPilotStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}
