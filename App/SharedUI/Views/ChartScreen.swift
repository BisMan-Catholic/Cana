import CanaKit
import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif

struct ChartScreen: View {
    @Environment(ChartSession.self) private var session
    var cycleStart: LocalDate?

    @State private var selected: LocalDate?
    @State private var editingDate: LocalDate?
    @State private var sendingCycle: LocalDate?

    private var cycle: CycleRecord? {
        let start = selected ?? cycleStart
        return session.cycles.first { $0.start == start } ?? session.currentCycle
    }

    var body: some View {
        Group {
            if let cycle {
                content(cycle)
            } else {
                ContentUnavailableView("No cycles yet", systemImage: "calendar.badge.plus",
                                       description: Text("Log the first day of a period to start charting."))
            }
        }
        .navigationTitle(cycle.map { "Cycle from \($0.start.mediumLabel)" } ?? "Chart")
        .toolbar {
            if session.cycles.count > 1 {
                ToolbarItem {
                    Menu {
                        ForEach(session.cycles.reversed()) { c in
                            Button(c.title) { selected = c.start }
                        }
                    } label: {
                        Label("Cycle", systemImage: "calendar")
                    }
                }
            }
            if let cycle {
                ToolbarItem {
                    Menu {
                        Button {
                            exportPDF(cycle)
                        } label: {
                            Label("Export PDF", systemImage: "doc.richtext")
                        }
                        Button {
                            sendingCycle = cycle.start
                        } label: {
                            Label("Send to a provider", systemImage: "paperplane")
                        }
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .sheet(item: $editingDate) { date in
            NavigationStack { LogDayView(date: date) }
        }
        .sheet(item: $sendingCycle) { start in
            NavigationStack { SendCycleView(initialCycle: start) }
        }
    }

    private func content(_ cycle: CycleRecord) -> some View {
        let interp = cycle.interpretation
        let showTemps = session.method.usesTemperatureChart || cycle.days.contains { $0.entry?.temperatureCelsius != nil }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 2) {
                            ForEach(cycle.days) { day in
                                Button {
                                    if session.canEditChart { editingDate = day.date }
                                } label: {
                                    DayColumn(day: day, method: session.method, unit: session.unit,
                                              isToday: day.date == session.today)
                                }
                                .buttonStyle(.plain)
                                .id(day.date)
                            }
                            if let interruption = cycle.input.interruption {
                                InterruptionMarker(interruption: interruption).id("interruption")
                            }
                        }
                        .padding(.horizontal)
                    }
                    .onAppear {
                        if cycle.input.interruption != nil { proxy.scrollTo("interruption", anchor: .trailing) }
                        else if let last = cycle.days.last?.date { proxy.scrollTo(last, anchor: .trailing) }
                    }
                }

                if showTemps {
                    TemperatureChartView(days: cycle.days, unit: session.unit,
                                         coverline: interp.coverline, firstHigher: interp.firstHigherTempDay)
                        .frame(height: 200)
                        .padding(.horizontal)
                }

                ChartLegend(method: session.method).padding(.horizontal)

                Card {
                    Text("Summary").font(.headline)
                    ForEach(interp.summary, id: \.self) { Text($0).font(.subheadline) }
                    Text("Tap a day to edit it. These are suggestions from the \(session.method.shortName) rules; your instructor's reading comes first.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)
            }
            .padding(.vertical)
        }
    }

    private func exportPDF(_ cycle: CycleRecord) {
        let doc = PrintableCycle(session: session, cycle: cycle, providerName: nil)
        let data = ChartPDF.render(doc)
        guard let url = TempFile.write(data, name: doc.fileName) else { return }
        FileSharer.share(url)
    }
}

/// Shares or saves an exported file, then deletes it.
@MainActor
enum FileSharer {
    static func share(_ url: URL) {
        #if os(iOS)
        guard let presenter = UIApplication.topViewController else {
            TempFile.remove(url)
            return
        }
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        // Called when the sheet closes, shared or not; anything it shared has its own copy by then.
        vc.completionWithItemsHandler = { _, _, _, _ in TempFile.remove(url) }
        vc.popoverPresentationController?.sourceView = presenter.view
        vc.popoverPresentationController?.sourceRect = CGRect(x: presenter.view.bounds.maxX - 40, y: 60, width: 1, height: 1)
        presenter.present(vc, animated: true)
        #elseif os(macOS)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = url.lastPathComponent
        if let type = UTType(filenameExtension: url.pathExtension) { panel.allowedContentTypes = [type] }
        if panel.runModal() == .OK, let destination = panel.url {
            try? FileManager.default.removeItem(at: destination)
            try? FileManager.default.copyItem(at: url, to: destination)
        }
        TempFile.remove(url)
        #endif
    }
}

struct CyclesView: View {
    @Environment(ChartSession.self) private var session

    var body: some View {
        List {
            if session.cycles.isEmpty {
                ContentUnavailableView("No cycles yet", systemImage: "calendar",
                                       description: Text("Cycles appear here once you mark the first day of a period."))
            }
            ForEach(session.cycles.reversed()) { cycle in
                // Newest first, so a pregnancy shows between the cycle it ended and the next one.
                if let interruption = cycle.input.interruption {
                    InterruptionMarker(interruption: interruption, compact: true)
                }
                NavigationLink(value: cycle.start) {
                    CycleRow(cycle: cycle, method: session.method)
                }
            }
        }
        .navigationTitle("Cycles")
        .navigationDestination(for: LocalDate.self) { start in
            ChartScreen(cycleStart: start)
        }
    }
}

struct CycleRow: View {
    let cycle: CycleRecord
    let method: ChartMethod

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(cycle.start.longLabel).font(.headline)
                Spacer()
                Text(lengthText)
                    .font(.subheadline)
                    .foregroundStyle(cycle.isCurrent ? Theme.teal : .secondary)
            }
            if let peak = cycle.interpretation.peakDay, let cd = cycle.interpretation.cycleDay(of: peak) {
                Text("Peak: cycle day \(cd)").font(.subheadline).foregroundStyle(.secondary)
            }
            CycleStrip(days: Array(cycle.days.prefix(40)), usesStamps: method.usesStamps)
        }
        .padding(.vertical, 4)
    }

    private var lengthText: String {
        if let interruption = cycle.input.interruption {
            let charted = cycle.start.days(to: interruption.lastDay) + 1
            return interruption.kind == .pregnancy ? "Pregnancy at day \(charted)" : "\(charted) days charted"
        }
        return cycle.length.map { "\($0) days" } ?? "Current"
    }
}

/// A cycle's days as a row of small stamps, shrunk only as much as it takes to
/// fit the row, so a long cycle never pushes the row wider than the screen.
private struct CycleStrip: View {
    let days: [DayInterpretation]
    let usesStamps: Bool

    private static let fullSize: CGFloat = 8
    private static let spacing: CGFloat = 2

    var body: some View {
        GeometryReader { proxy in
            let size = stampSize(for: proxy.size.width)
            HStack(spacing: Self.spacing) {
                ForEach(days) { day in
                    StampView(day: day, usesStamps: usesStamps, size: size)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(height: Self.fullSize * StampView.aspect)
    }

    private func stampSize(for width: CGFloat) -> CGFloat {
        guard !days.isEmpty, width > 0 else { return Self.fullSize }
        let count = CGFloat(days.count)
        let fitting = (width - Self.spacing * (count - 1)) / count
        return max(1, min(Self.fullSize, fitting))
    }
}
