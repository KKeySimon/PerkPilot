import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var store: PerkPilotStore

    var body: some View {
        TabView {
            PerksTabView()
                .tabItem {
                    Label("Perks", systemImage: "checklist")
                }

            OptimizerTabView()
                .tabItem {
                    Label("Categories", systemImage: "square.grid.2x2")
                }

            PointsTabView()
                .tabItem {
                    Label("Rewards", systemImage: "airplane")
                }

            RoiSubTabView()
                .tabItem {
                    Label("Goals", systemImage: "chart.bar")
                }

            WalletTabView()
                .tabItem {
                    Label("Accounts", systemImage: "creditcard")
                }
        }
        .tint(CopilotTheme.sky)
    }
}
