import CanaKit
import SwiftUI

struct RootView: View {
    @Environment(ChartSession.self) private var session
    /// The widget's plus or the Chart Today control asked for today's entry; shown once
    /// the chart has loaded.
    @State private var wantsTodayEntry = false
    @State private var widgetEntryDate: LocalDate?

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
        .onOpenURL { url in
            guard url == WidgetSnapshot.logTodayURL else { return }
            wantsTodayEntry = true
            openTodayEntryIfReady()
        }
        .onChange(of: TodayEntryRequest.shared.isPending, initial: true) { _, isPending in
            guard isPending else { return }
            TodayEntryRequest.shared.isPending = false
            wantsTodayEntry = true
            openTodayEntryIfReady()
        }
        .onChange(of: session.hasLoaded) { openTodayEntryIfReady() }
        .sheet(item: $widgetEntryDate) { date in
            NavigationStack { LogDayView(date: date) }
        }
    }

    /// Opens today's entry from the widget or the control once the chart is loaded, if this
    /// person can chart it. A request that arrives before then waits for the load.
    private func openTodayEntryIfReady() {
        guard wantsTodayEntry, session.hasLoaded else { return }
        wantsTodayEntry = false
        guard !session.needsOnboarding, session.chart != nil, session.canEditChart else { return }
        widgetEntryDate = .today()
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
