import CanaKit
import SwiftUI

struct RootView: View {
    @Environment(ChartSession.self) private var session

    var body: some View {
        Group {
            if !session.hasLoaded {
                ProgressView()
            } else if session.needsOnboarding {
                OnboardingView()
            } else if session.role == .provider && session.chart == nil {
                NavigationStack { ProviderHomeView() }
            } else {
                MainTabs()
            }
        }
        .tint(Theme.teal)
        .task(id: session.role) {
            await ReminderService.update(for: session.role, wifeName: session.wifeName)
        }
    }
}

struct MainTabs: View {
    @Environment(ChartSession.self) private var session

    var body: some View {
        TabView {
            Tab("Today", systemImage: "sun.horizon") {
                NavigationStack { TodayView() }
            }
            Tab("Chart", systemImage: "chart.dots.scatter") {
                NavigationStack { ChartScreen() }
            }
            Tab("Cycles", systemImage: "calendar") {
                NavigationStack { CyclesView() }
            }
            Tab("Share", systemImage: "person.2") {
                NavigationStack { ShareHubView() }
            }
            if !session.receivedSnapshots.isEmpty {
                Tab("Shared with me", systemImage: "tray") {
                    NavigationStack { ProviderHomeView() }
                }
            }
            Tab("Settings", systemImage: "gearshape") {
                NavigationStack { SettingsView() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .modifier(DuplicateChartsAlert())
    }
}
