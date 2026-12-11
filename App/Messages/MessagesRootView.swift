import CanaKit
import Messages
import SwiftUI

/// The iMessage app's views. Also compiled into the iPhone app for App Store screenshots.
struct MessagesRootView: View {
    let model: MessagesModel

    var body: some View {
        Group {
            if let selected = model.selected, model.style != .compact {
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
                StampView(day: today, usesStamps: session.method.usesStamps, size: 44)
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
            HStack(spacing: 10) {
                Button {
                    if let current { model.send(current) }
                } label: {
                    Label(current?.isCurrent == true ? "Send This Cycle" : "Send Last Cycle",
                          systemImage: "paperplane.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(current == nil)

                Button("Other Cycles") { model.expand() }
                    .buttonStyle(.bordered)
            }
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
