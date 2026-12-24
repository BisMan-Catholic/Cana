import CanaKit
import SwiftUI
import WatchKit

@main
struct CanaWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = ChartSession.shared

    init() {
        if ScreenshotMode.isActive {
            MainActor.assumeIsolated { ScreenshotMode.seed(ChartSession.shared) }
        }
        if SchemaSetup.isActive {
            Task { @MainActor in exit(await SchemaSetup.run() ? 0 : 1) }
        }
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(session)
                .tint(Theme.teal)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                session.reload()
                Task { await session.refreshIdentity() }
            }
        }
    }
}

final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        // Screenshot mode has no iCloud or push notifications.
        guard !ScreenshotMode.isActive else { return }
        WKApplication.shared().registerForRemoteNotifications()
    }
}

struct WatchRootView: View {
    @Environment(ChartSession.self) private var session

    var body: some View {
        NavigationStack {
            if session.chart == nil || session.role == nil || session.role == .provider {
                VStack(spacing: 8) {
                    Image("Logo").resizable().frame(width: 48, height: 48).clipShape(Circle())
                    Text("Set up Cana on your iPhone first.")
                        .multilineTextAlignment(.center)
                        .font(.footnote)
                }
            } else {
                WatchTodayView()
            }
        }
    }
}

struct WatchTodayView: View {
    @Environment(ChartSession.self) private var session

    var body: some View {
        let day = session.todayInterpretation
        List {
            Section {
                HStack(spacing: 10) {
                    StampView(day: day, usesStamps: session.method.usesStamps, size: 34)
                    VStack(alignment: .leading) {
                        if let cd = session.currentCycle?.interpretation.cycleDay(of: session.today) {
                            Text("Day \(cd)").font(.headline)
                        }
                        Text(day?.peakMark.map { $0 == .peak ? "Peak" : "Peak + \($0.label)" } ?? day?.phase.label ?? "Not charted")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .privacySensitive()
                if let outlook = session.peakOutlook, outlook.level == .soon || outlook.level == .possible {
                    Label(outlook.headline, systemImage: "sparkles")
                        .font(.caption2)
                        .foregroundStyle(Theme.teal)
                        .privacySensitive()
                }
            }
            if session.canEditChart {
                NavigationLink {
                    WatchLogView(date: session.today)
                } label: {
                    Label(day?.entry == nil ? "Log today" : "Edit today", systemImage: "plus.circle.fill")
                }
                if session.role == .husband {
                    Text("Ask \(session.wifeName) about today's observations.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if let cycle = session.currentCycle {
                Section("Recent") {
                    ForEach(cycle.days.suffix(5).reversed()) { d in
                        HStack {
                            StampView(day: d, usesStamps: session.method.usesStamps, size: 20)
                            Text(d.date.shortLabelWatch)
                            Spacer()
                            Text(Notation.mucus(d.entry, method: session.method)).font(.caption2)
                        }
                    }
                }
            }
        }
        .navigationTitle("Cana")
    }
}

extension LocalDate {
    var shortLabelWatch: String { "\(month)/\(day)" }
}

/// Quick logging on the wrist: bleeding, mucus, temperature, monitor, intercourse.
struct WatchLogView: View {
    @Environment(ChartSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let date: LocalDate

    @State private var draft: DayEntry
    @State private var startsCycle = false
    @State private var recordTemp = false
    @State private var tempValue: Double = 97.5
    @State private var loaded = false

    init(date: LocalDate) {
        self.date = date
        _draft = State(initialValue: DayEntry(date: date))
    }

    private var unit: TemperatureUnit { session.unit }

    var body: some View {
        Form {
            Picker("Bleeding", selection: $draft.bleeding) {
                Text("None").tag(Bleeding?.none)
                ForEach(Bleeding.allCases) { Text($0.label).tag(Optional($0)) }
            }
            if draft.bleeding != nil {
                Toggle("New cycle", isOn: $startsCycle)
            }
            if session.tracks(.mucus) {
                Toggle("Mucus observed", isOn: Binding(get: { draft.mucus != nil }, set: { draft.mucus = $0 ? (draft.mucus ?? MucusObservation()) : nil }))
                if draft.mucus != nil {
                    Picker("Sensation", selection: Binding(get: { draft.mucus?.sensation ?? .dry }, set: { draft.mucus?.sensation = $0 })) {
                        ForEach(Sensation.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Slippery", isOn: Binding(get: { draft.mucus?.lubricative ?? false }, set: { draft.mucus?.lubricative = $0 }))
                    Picker("Stretch", selection: Binding(get: { draft.mucus?.stretch ?? .none }, set: { draft.mucus?.stretch = $0 })) {
                        ForEach(Stretch.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Clear", isOn: Binding(
                        get: { draft.mucus?.colors.contains(.clear) ?? false },
                        set: { on in if on { draft.mucus?.colors.insert(.clear) } else { draft.mucus?.colors.remove(.clear) } }))
                }
            }
            if session.tracks(.temperature) {
                Toggle("Temperature", isOn: $recordTemp)
                if recordTemp {
                    Stepper(value: $tempValue, in: unit == .fahrenheit ? 95...101 : 35...38.5, step: unit == .fahrenheit ? 0.1 : 0.05) {
                        Text(String(format: unit == .fahrenheit ? "%.1f%@" : "%.2f%@", tempValue, unit.symbol))
                            .font(.title3.monospacedDigit())
                    }
                }
            }
            if session.tracks(.monitor) {
                Picker("Monitor", selection: $draft.monitor) {
                    Text("—").tag(MonitorReading?.none)
                    ForEach(MonitorReading.allCases) { Text($0.label).tag(Optional($0)) }
                }
            }
            Toggle("Intercourse", isOn: $draft.intercourse)
            Button("Save") { save() }
                .buttonStyle(.borderedProminent)
        }
        .navigationTitle(date.shortLabelWatch)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            draft = session.entry(for: date)
            startsCycle = session.isCycleStart(date)
            if let c = draft.temperatureCelsius {
                recordTemp = true
                tempValue = unit.fromCelsius(c)
            } else {
                tempValue = unit == .fahrenheit ? 97.5 : 36.4
            }
        }
    }

    private func save() {
        var entry = draft
        entry.temperatureCelsius = recordTemp ? unit.toCelsius(tempValue) : nil
        if !recordTemp { entry.temperatureMinutes = nil }
        if recordTemp && entry.temperatureMinutes == nil {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: .now)
            entry.temperatureMinutes = (parts.hour ?? 6) * 60 + (parts.minute ?? 0)
        }
        let starts = startsCycle || (session.suggestsNewCycle(for: entry) && !session.isCycleStart(date))
        session.save(entry, startsCycle: entry.bleeding != nil && starts)
        dismiss()
    }
}
