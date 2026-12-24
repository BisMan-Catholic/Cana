import CanaKit
import SwiftUI

struct TodayView: View {
    @Environment(ChartSession.self) private var session
    @State private var editingDate: LocalDate?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                statusCard
                if session.role == .husband {
                    husbandCard
                }
                if !session.canEditChart {
                    Label("This chart is view-only for you.", systemImage: "eye")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let cycle = session.currentCycle {
                    recentDays(cycle)
                    let outlook = session.peakOutlook
                    if !cycle.interpretation.summary.isEmpty || outlook != nil {
                        Card {
                            Text("This cycle").font(.headline)
                            ForEach(cycle.interpretation.summary, id: \.self) { line in
                                Text(line).font(.subheadline)
                            }
                            Text("Suggestions from the \(session.method.shortName) rules. Your instructor's reading comes first.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let outlook {
                                Divider()
                                PeakOutlookView(outlook: outlook)
                            }
                        }
                    }
                } else {
                    Card {
                        Text("Start your first cycle").font(.headline)
                        Text("Log the first day of a period and mark it as the start of a new cycle. You can also import past charts in Settings.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Today")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editingDate = session.today
                } label: {
                    Label("Log today", systemImage: "plus.circle.fill")
                }
                .disabled(!session.canEditChart)
            }
        }
        .sheet(item: $editingDate) { date in
            NavigationStack { LogDayView(date: date) }
        }
    }

    private var statusCard: some View {
        let day = session.todayInterpretation
        let cycleDay = session.currentCycle?.interpretation.cycleDay(of: session.today)
        return Card {
            HStack(alignment: .center, spacing: 16) {
                StampView(day: day, usesStamps: session.method.usesStamps, size: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.today.longLabel).font(.subheadline).foregroundStyle(.secondary)
                    if let cycleDay {
                        Text("Cycle day \(cycleDay)").font(.title2.bold())
                    }
                    Text(phaseText(day)).font(.headline).foregroundStyle(Theme.teal)
                    Text(session.method.displayName).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            if let notes = day?.notes, !notes.isEmpty {
                ForEach(notes, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }
            }
            Button {
                editingDate = session.today
            } label: {
                Text(day?.entry == nil ? "Log today's observations" : "Edit today").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!session.canEditChart)
        }
    }

    private func phaseText(_ day: DayInterpretation?) -> String {
        guard let day else { return "Nothing charted yet" }
        if day.entry == nil { return "Not charted yet today" }
        if let mark = day.peakMark {
            return mark == .peak ? "Peak day" : "Peak + \(mark.label)"
        }
        return day.phase.label
    }

    private var husbandCard: some View {
        Card {
            Label("Charting for \(session.wifeName)", systemImage: "hands.and.sparkles")
                .font(.headline)
            Text("Ask \(session.wifeName) about today's observations and record them here. Keeping the chart together helps you both understand her cycle.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func recentDays(_ cycle: CycleRecord) -> some View {
        let days = Array(cycle.days.suffix(10))
        return Card {
            HStack {
                Text("Recent days").font(.headline)
                Spacer()
                ChartLegendButton(method: session.method)
            }
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(days) { day in
                            Button {
                                if session.canEditChart { editingDate = day.date }
                            } label: {
                                DayColumn(day: day, method: session.method, unit: session.unit, isToday: day.date == session.today)
                            }
                            .buttonStyle(.plain)
                            .id(day.date)
                        }
                    }
                }
                .onAppear { if let last = days.last?.date { proxy.scrollTo(last, anchor: .trailing) } }
            }
        }
    }
}

/// Predictable Peak Day, at the end of This cycle.
struct PeakOutlookView: View {
    let outlook: PeakOutlook

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(outlook.headline, systemImage: icon)
                .font(.subheadline.bold())
                .foregroundStyle(outlook.level == .soon ? Theme.teal : .primary)
            ForEach(outlook.lines, id: \.self) { line in
                Text(line).font(.subheadline)
            }
            Text(PeakOutlook.footnote)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var icon: String {
        switch outlook.level {
        case .soon: "sparkles"
        case .possible: "arrow.up.forward.circle"
        case .notYet: "calendar"
        case .later: "hourglass"
        }
    }
}

extension LocalDate: @retroactive Identifiable {
    public var id: String { description }
}

struct ChartLegendButton: View {
    let method: ChartMethod
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Image(systemName: "info.circle")
        }
        .popover(isPresented: $showing) {
            ChartLegend(method: method)
                .padding()
                .presentationCompactAdaptation(.popover)
        }
        .accessibilityLabel("Chart legend")
    }
}
