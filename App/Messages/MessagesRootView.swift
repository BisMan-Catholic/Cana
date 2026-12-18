import CanaKit
import Messages
import SwiftUI

/// The iMessage app's views. Also compiled into the iPhone app for App Store screenshots.
struct MessagesRootView: View {
    let model: MessagesModel

    var body: some View {
        Group {
            if let date = model.chartingDate, model.style != .compact {
                NavigationStack {
                    LogDayView(date: date) { model.finishCharting($0) }
                }
            } else if let day = model.selectedDay, model.style != .compact {
                ReceivedDayView(model: model, payload: day)
            } else if let selected = model.selected, model.style != .compact {
                ReceivedCycleView(model: model, payload: selected)
            } else if !model.session.hasLoaded {
                ProgressView()
            } else if !model.canSend {
                NoChartView(isProvider: model.session.role == .provider)
            } else if model.style == .compact {
                CompactSendView(model: model)
            } else {
                CycleListView(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tint(Theme.teal)
    }
}

/// The current cycle at a glance, with one tap to send it.
private struct CompactSendView: View {
    let model: MessagesModel

    var body: some View {
        let session = model.session
        let current = model.cycles.first
        let today = session.todayInterpretation
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                StampView(day: today, usesStamps: session.method.usesStamps, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.chart?.displayTitle ?? "Our chart").font(.headline)
                    if let day = session.currentCycle?.interpretation.cycleDay(of: session.today) {
                        Text("Cycle day \(day) · \(session.method.shortName)").font(.subheadline)
                    }
                    Text(MessagesText.phase(today))
                        .font(.caption)
                        .foregroundStyle(Theme.teal)
                }
                Spacer(minLength: 0)
            }
            if model.canChart {
                Button {
                    model.startCharting()
                } label: {
                    Label(today?.entry == nil ? "Chart Today" : "Edit Today", systemImage: "square.and.pencil")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            HStack(spacing: 10) {
                Button {
                    if let current { model.send(current) }
                } label: {
                    Label(current?.isCurrent == true ? "Send This Cycle" : "Send Last Cycle",
                          systemImage: "paperplane.fill")
                        .frame(maxWidth: .infinity)
                }
                .disabled(current == nil)

                Button("Other Cycles") { model.expand() }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding()
    }
}

/// Every cycle, newest first, with a preview of the bubble it sends.
private struct CycleListView: View {
    let model: MessagesModel
    @State private var chosen: LocalDate?

    var body: some View {
        @Bindable var model = model
        let cycles = model.cycles
        let cycle = cycles.first { $0.start == chosen } ?? cycles.first
        NavigationStack {
            List {
                if let cycle {
                    Section {
                        ChartBubbleCard(doc: model.printable(cycle))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .frame(maxWidth: .infinity)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                    Section {
                        Toggle("Attach the PDF", isOn: $model.includePDF)
                        Button {
                            model.send(cycle)
                        } label: {
                            Label("Send", systemImage: "paperplane.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .listRowBackground(Color.clear)
                    } footer: {
                        Text("The PDF is the same one Cana emails to a provider. Anyone can open it, and Cana imports it exactly.")
                    }
                }
                Section("Cycles") {
                    ForEach(cycles) { item in
                        Button {
                            chosen = item.start
                        } label: {
                            HStack {
                                Text(item.title).foregroundStyle(.primary)
                                Spacer()
                                if item.start == cycle?.start {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.teal)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(model.session.chart?.displayTitle ?? "Cana")
            .inlineNavigationTitle()
        }
    }
}

/// A chart bubble someone sent. A spouse sees the live cycle from the shared chart.
private struct ReceivedCycleView: View {
    let model: MessagesModel
    let payload: CycleBubblePayload

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let cycle = model.selectedCycle {
                    ChartBubbleCard(doc: model.printable(cycle))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .frame(maxWidth: .infinity)
                    ForEach(cycle.interpretation.summary, id: \.self) { Text($0).font(.subheadline) }
                    Text("This is the cycle as it is now in your shared chart.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(payload.title).font(.headline)
                    Text("Cycle from \(payload.start.longLabel)\(payload.method.map { " · \($0.displayName)" } ?? "")")
                        .font(.subheadline)
                    Text("The full chart is in the PDF sent with this message. Open it to read the cycle, or import it into Cana.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding()
        }
    }
}

/// A day someone charted and sent. Shows the day as it is now in the shared chart.
private struct ReceivedDayView: View {
    let model: MessagesModel
    let payload: DayBubblePayload

    var body: some View {
        let session = model.session
        let day = model.isOnThisChart(payload) ? session.cycle(containing: payload.date)?.interpretation.day(payload.date) : nil
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let day {
                    DayBubbleCard(day: day, method: session.method, unit: session.unit,
                                  title: session.chart?.displayTitle ?? "Cana", isToday: payload.date == session.today)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .frame(maxWidth: .infinity)
                    if let note = day.entry?.note, !note.isEmpty {
                        Text(note).font(.subheadline)
                    }
                    Text("This is the day as it is now in your shared chart.")
                        .font(.caption).foregroundStyle(.secondary)
                    if model.canChart {
                        Button {
                            model.startCharting(payload.date)
                        } label: {
                            Label("Edit This Day", systemImage: "square.and.pencil").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                } else {
                    Text("Charted \(payload.date.longLabel)").font(.headline)
                    Text("This day is on a chart that isn't shared with this iCloud account, or it hasn't synced yet.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if model.canChart, payload.date != session.today {
                    Button {
                        model.startCharting()
                    } label: {
                        Label("Chart Today", systemImage: "plus").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
            .padding()
        }
    }
}

private struct NoChartView: View {
    let isProvider: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image("Logo").resizable().frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 10))
            Text(isProvider ? "Cycles shared with you" : "Set up your chart in Cana").font(.headline)
            Text(isProvider
                 ? "Cycles couples send you open in Cana. Only the wife and husband can send their chart from Messages."
                 : "Open Cana to start or join your chart. Then send any cycle from here.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}

enum MessagesText {
    /// The day's observations in the method's notation, e.g. "10KL x1 · 97.8°F · LH+".
    static func observations(_ day: DayInterpretation, method: ChartMethod, unit: TemperatureUnit) -> String {
        let parts = [Notation.mucus(day.entry, method: method),
                     Notation.temperature(day.entry, unit: unit),
                     Notation.hormones(day.entry)]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? phase(day) : parts.joined(separator: " · ")
    }

    static func phase(_ day: DayInterpretation?) -> String {
        guard let day else { return "Nothing charted yet" }
        if day.entry == nil { return "Not charted yet today" }
        if let mark = day.peakMark { return mark == .peak ? "Peak day" : "Peak + \(mark.label)" }
        return day.phase.label
    }
}

/// The picture in a chart bubble: the cycle's last ten days and its temperatures, drawn
/// with the same components as the chart and the PDF.
struct ChartBubbleCard: View {
    let doc: PrintableCycle

    static let width: CGFloat = 320
    private static let maxDays = 10

    private var days: [DayInterpretation] { Array(doc.cycle.days.suffix(Self.maxDays)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image("Logo")
                    .resizable()
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 1) {
                    Text(doc.title).font(.system(size: 14, weight: .bold))
                    Text("\(doc.method.displayName) · \(doc.rangeText)")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(days) { day in
                    DayColumn(day: day, method: doc.method, unit: doc.unit, width: 28.8)
                }
            }
            if doc.showsTemperature {
                TemperatureChartView(days: days, unit: doc.unit,
                                     coverline: doc.cycle.interpretation.coverline,
                                     firstHigher: doc.cycle.interpretation.firstHigherTempDay)
                    .frame(height: 70)
                    .font(.system(size: 7))
            }
            if let line = doc.cycle.interpretation.summary.first {
                Text(line).font(.system(size: 9)).lineLimit(2)
            }
        }
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}

/// The picture in a day bubble: the stamp, cycle day and observations. Intercourse isn't
/// shown, since a bubble can be forwarded beyond the couple.
struct DayBubbleCard: View {
    let day: DayInterpretation
    let method: ChartMethod
    let unit: TemperatureUnit
    let title: String
    let isToday: Bool

    static let width: CGFloat = 300

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            StampView(day: day, usesStamps: method.usesStamps, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
                Text("Cycle day \(day.cycleDay) · \(isToday ? "Today" : day.date.mediumLabel)")
                    .font(.system(size: 15, weight: .bold))
                Text(MessagesText.observations(day, method: method, unit: unit))
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(MessagesText.phase(day))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.teal)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}
