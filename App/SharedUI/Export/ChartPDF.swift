import CanaKit
import PDFKit
import SwiftUI

/// Everything a printed cycle needs.
struct PrintableCycle {
    let title: String
    let method: ChartMethod
    let unit: TemperatureUnit
    let cycle: CycleRecord
    let providerName: String?
    let preparedOn: Date
    let csv: String

    static let daysPerPage = 25

    var pages: [[DayInterpretation]] {
        let days = cycle.days
        guard !days.isEmpty else { return [[]] }
        return stride(from: 0, to: days.count, by: Self.daysPerPage).map {
            Array(days[$0..<min($0 + Self.daysPerPage, days.count)])
        }
    }

    var showsTemperature: Bool {
        method.usesTemperatureChart || cycle.days.contains { $0.entry?.temperatureCelsius != nil }
    }

    var rangeText: String {
        let start = cycle.start.mediumLabel
        let last = cycle.days.last?.date ?? cycle.start
        let length = cycle.length.map { "\($0) days" } ?? "in progress"
        return "\(start) – \(last.mediumLabel), \(last.year) · \(length)"
    }

    var fileName: String {
        "Cana \(method.shortName) cycle \(cycle.start.description).pdf"
    }

    @MainActor
    init(session: ChartSession, cycle: CycleRecord, providerName: String?) {
        title = session.chart?.displayTitle ?? "Cana chart"
        method = session.method
        unit = session.unit
        self.cycle = cycle
        self.providerName = providerName
        preparedOn = .now
        let last = cycle.days.last?.date ?? cycle.start
        csv = session.exportCSV(range: cycle.start...last)
    }
}

/// US Letter landscape pages rendered from SwiftUI.
struct ChartPrintPage: View {
    let doc: PrintableCycle
    let index: Int
    let total: Int
    let days: [DayInterpretation]

    static let size = CGSize(width: 792, height: 612)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image("Logo")
                    .resizable()
                    .frame(width: 36, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 2) {
                    Text(doc.title).font(.system(size: 16, weight: .bold))
                    Text("\(doc.method.displayName) · \(doc.rangeText)").font(.system(size: 10))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    if let provider = doc.providerName { Text("Prepared for \(provider)") }
                    Text("Prepared \(doc.preparedOn.formatted(date: .abbreviated, time: .omitted))")
                    Text("Page \(index + 1) of \(total)")
                }
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
            }
            Divider()
            HStack(alignment: .top, spacing: 0) {
                ForEach(days) { day in
                    DayColumn(day: day, method: doc.method, unit: doc.unit, width: 28.8)
                }
            }
            if doc.showsTemperature {
                TemperatureChartView(
                    days: days, unit: doc.unit,
                    coverline: doc.cycle.interpretation.coverline,
                    firstHigher: doc.cycle.interpretation.firstHigherTempDay)
                .frame(height: 140)
            }
            if index == total - 1 {
                summary
            }
            Spacer(minLength: 0)
            Text("Charted with Cana. Phases, stamps and Peak are suggestions based on the method's published rules and may differ from your instructor's reading. Cana is not a medical device.")
                .font(.system(size: 7))
                .foregroundStyle(.secondary)
        }
        .padding(36)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    private var summary: some View {
        let notes = doc.cycle.days.compactMap { d -> String? in
            guard let n = d.entry?.note, !n.isEmpty else { return nil }
            return "CD \(d.cycleDay) (\(d.date.shortLabel)): \(n)"
        }
        return HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Summary").font(.system(size: 10, weight: .bold))
                ForEach(doc.cycle.interpretation.summary, id: \.self) { Text($0) }
            }
            if !notes.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Notes").font(.system(size: 10, weight: .bold))
                    ForEach(notes.prefix(8), id: \.self) { Text($0).lineLimit(2) }
                    if notes.count > 8 { Text("+ \(notes.count - 8) more in the attached data") }
                }
            }
        }
        .font(.system(size: 8.5))
    }
}

@MainActor
enum ChartPDF {
    nonisolated static let csvMarker = "cana-csv-v1"

    static func render(_ doc: PrintableCycle) -> Data {
        let pages = doc.pages
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: ChartPrintPage.size)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        for (i, days) in pages.enumerated() {
            let renderer = ImageRenderer(content: ChartPrintPage(doc: doc, index: i, total: pages.count, days: days))
            renderer.proposedSize = ProposedViewSize(ChartPrintPage.size)
            context.beginPDFPage(nil)
            renderer.render { _, draw in draw(context) }
            context.endPDFPage()
        }
        context.closePDF()
        return embed(csv: doc.csv, title: "\(doc.title) — \(doc.rangeText)", in: data as Data)
    }

    /// Stores the cycle's CSV in the PDF's metadata so Cana can import it exactly.
    nonisolated static func embed(csv: String, title: String, in pdf: Data) -> Data {
        guard let document = PDFDocument(data: pdf) else { return pdf }
        var attributes = document.documentAttributes ?? [:]
        attributes[PDFDocumentAttribute.titleAttribute] = title
        attributes[PDFDocumentAttribute.creatorAttribute] = "Cana"
        attributes[PDFDocumentAttribute.keywordsAttribute] = [csvMarker, Data(csv.utf8).base64EncodedString()]
        document.documentAttributes = attributes
        return document.dataRepresentation() ?? pdf
    }

    nonisolated static func embeddedCSV(in document: PDFDocument) -> String? {
        let raw = document.documentAttributes?[PDFDocumentAttribute.keywordsAttribute]
        var tokens: [String] = []
        if let list = raw as? [String] {
            tokens = list.flatMap { $0.split(whereSeparator: { $0 == "," || $0 == " " || $0 == "\n" }).map(String.init) }
        } else if let text = raw as? String {
            tokens = text.split(whereSeparator: { $0 == "," || $0 == " " || $0 == "\n" }).map(String.init)
        }
        guard let i = tokens.firstIndex(of: csvMarker), i + 1 < tokens.count,
              let data = Data(base64Encoded: tokens[i + 1]) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

enum ChartFileImporter {
    enum Failure: LocalizedError {
        case unreadable
        var errorDescription: String? { "Cana couldn't read this file." }
    }

    /// Reads a Cana CSV, another app's CSV, a Cana PDF (exact), a FertilityCare App
    /// chart PDF, or another PDF (best effort).
    static func read(_ url: URL) throws -> ChartImportResult {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }

        if url.pathExtension.lowercased() == "pdf" {
            guard let document = PDFDocument(url: url) else { throw Failure.unreadable }
            if let csv = ChartPDF.embeddedCSV(in: document) {
                return try ChartCSV.importCSV(csv)
            }
            let pages = PDFWords.pages(of: document)
            if FertilityCareImporter.recognizes(pages) {
                let result = FertilityCareImporter.parse(pages)
                if !result.entries.isEmpty { return result }
            }
            let result = ChartTextImporter.parse(document.string ?? "")
            if result.entries.isEmpty { throw ChartImportError.nothingRecognized }
            return result
        }
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw Failure.unreadable
        }
        return try ChartCSV.importCSV(text)
    }
}
