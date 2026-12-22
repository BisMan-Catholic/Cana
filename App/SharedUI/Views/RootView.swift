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
            ReminderService.refresh(from: session)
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
    @AppStorage(TabOrder.key) private var savedOrder = ""
    @State private var selection: MainTab

    init() {
        _selection = State(initialValue: TabOrder.saved.first ?? .today)
    }

    /// The tabs in the order set in Settings › Tab Order, leaving out Shared with me
    /// until someone has sent a cycle.
    private var tabs: [MainTab] {
        TabOrder.decode(savedOrder).filter { session.showsTab($0) }
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(tabs) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                    NavigationStack { screen(for: tab) }
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .modifier(DuplicateChartsAlert())
        .onChange(of: tabs) { _, tabs in
            if !tabs.contains(selection), let first = tabs.first { selection = first }
        }
    }

    @ViewBuilder
    private func screen(for tab: MainTab) -> some View {
        switch tab {
        case .today: TodayView()
        case .chart: ChartScreen()
        case .cycles: CyclesView()
        case .share: ShareHubView()
        case .sharedWithMe: ProviderHomeView()
        case .settings: SettingsView()
        }
    }
}
