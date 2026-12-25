import CanaKit
import PDFKit
import SwiftUI

/// What a provider sees: the cycles couples have shared with them.
struct ProviderHomeView: View {
    @Environment(ChartSession.self) private var session

    var body: some View {
        List {
            if session.receivedSnapshots.isEmpty {
                ContentUnavailableView {
                    Label("No shared cycles yet", systemImage: "tray")
                } description: {
                    Text("When a couple shares a cycle with you, open the link from their email on this device and it will appear here.")
                }
            }
            ForEach(session.receivedSnapshots, id: \.objectID) { snapshot in
                NavigationLink {
                    SnapshotDetailView(snapshot: snapshot)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(snapshot.title ?? "Cycle").font(.headline)
                        Text([snapshot.sharedByName, snapshot.method.displayName, snapshot.createdAt?.formatted(date: .abbreviated, time: .omitted)]
                            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Shared with me")
        .refreshable { session.reload() }
    }
}

struct SnapshotDetailView: View {
    @Environment(ChartSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let snapshot: CDCycleSnapshot

    enum Mode: String, CaseIterable { case chart = "Chart", pdf = "PDF" }
    @State private var mode: Mode = .chart
    @State private var confirmRemove = false

    private var isReceived: Bool { session.persistence.isFromSharedStore(snapshot) }

    var body: some View {
        VStack(spacing: 0) {
            Picker("View", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .padding()

            switch mode {
            case .chart: chart
            case .pdf: pdf
            }
        }
        .navigationTitle(snapshot.title ?? "Cycle")
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem {
                Menu {
                    if let data = snapshot.pdfData {
                        Button {
                            if let url = TempFile.write(data, name: "\(snapshot.title ?? "Cana cycle").pdf", fallbackName: "Cana cycle") { FileSharer.share(url) }
                        } label: {
                            Label("Export PDF", systemImage: "square.and.arrow.up")
                        }
                    }
                    Button(isReceived ? "Remove from my list" : "Stop sharing and delete", role: .destructive) {
                        confirmRemove = true
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog(isReceived ? "Remove this cycle?" : "Stop sharing this cycle?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) {
                Task {
                    if isReceived { await SharingService.shared.leave(snapshot) } else { await SharingService.shared.revoke(snapshot) }
                    dismiss()
                }
            }
        }
    }

    @ViewBuilder
    private var chart: some View {
        if let pair = snapshot.interpretation() {
            let input = pair.0
            let interp = pair.1
            let unit = snapshot.temperatureUnit
            let method = snapshot.method
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(method.displayName).font(.headline)
                        if let by = snapshot.sharedByName, !by.isEmpty { Text("Shared by \(by)").font(.subheadline).foregroundStyle(.secondary) }
                        Text("Read-only copy, \(input.entries.count) days charted").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 2) {
                            ForEach(interp.days) { DayColumn(day: $0, method: method, unit: unit) }
                        }
                        .padding(.horizontal)
                    }
                    if method.usesTemperatureChart || interp.days.contains(where: { $0.entry?.temperatureCelsius != nil }) {
                        TemperatureChartView(days: interp.days, unit: unit, coverline: interp.coverline, firstHigher: interp.firstHigherTempDay)
                            .frame(height: 200)
                            .padding(.horizontal)
                    }
                    ChartLegend(method: method).padding(.horizontal)
                    Card {
                        Text("Summary").font(.headline)
                        ForEach(interp.summary, id: \.self) { Text($0).font(.subheadline) }
                        let notes = interp.days.compactMap { d in d.entry?.note.map { "CD \(d.cycleDay): \($0)" } }
                        if !notes.isEmpty {
                            Text("Notes").font(.headline).padding(.top, 4)
                            ForEach(notes, id: \.self) { Text($0).font(.subheadline) }
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.bottom)
            }
        } else {
            ContentUnavailableView("Chart unavailable", systemImage: "exclamationmark.triangle",
                                   description: Text("This shared cycle has no chart data. Try the PDF view."))
        }
    }

    @ViewBuilder
    private var pdf: some View {
        if let data = snapshot.pdfData {
            PDFKitView(data: data)
        } else {
            ContentUnavailableView("No PDF", systemImage: "doc")
        }
    }
}

#if os(iOS)
struct PDFKitView: UIViewRepresentable {
    let data: Data
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(data: data)
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {}
}
#elseif os(macOS)
struct PDFKitView: NSViewRepresentable {
    let data: Data
    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(data: data)
        return view
    }
    func updateNSView(_ view: PDFView, context: Context) {}
}
#endif
