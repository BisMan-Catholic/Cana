import CanaKit
import Messages
import Observation
import SwiftUI
import UIKit
import os

/// Cana's iMessage app. Sends a cycle into the conversation as a chart bubble, with the
/// cycle's PDF attached (the same PDF "Send a cycle" emails, so Cana can import it exactly).
/// It reads the same chart as the app: the stores live in the app group and sync over iCloud.
final class MessagesViewController: MSMessagesAppViewController {
    private let model = MessagesModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        PersistenceController.shared.viewContext.transactionAuthor = "messages"
        model.controller = self

        let root = MessagesRootView(model: model)
            .environment(model.session)
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
    }

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        model.style = presentationStyle
        model.selected = conversation.selectedMessage.flatMap(CycleBubblePayload.init(message:))
        model.session.reload()
        Task { await model.session.refreshIdentity() }
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)
        model.style = presentationStyle
        if presentationStyle == .compact { model.selected = nil }
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        super.didSelect(message, conversation: conversation)
        model.selected = CycleBubblePayload(message: message)
    }
}

/// What a chart bubble carries in its URL, so a spouse with Cana can open the same cycle.
struct CycleBubblePayload: Equatable {
    var chartID: UUID?
    var start: LocalDate
    var methodRaw: String
    var title: String

    var url: URL {
        var components = URLComponents()
        components.scheme = "cana"
        components.host = "cycle"
        var items = [
            URLQueryItem(name: "start", value: start.description),
            URLQueryItem(name: "method", value: methodRaw),
            URLQueryItem(name: "title", value: title),
        ]
        if let chartID { items.append(URLQueryItem(name: "chart", value: chartID.uuidString)) }
        components.queryItems = items
        return components.url!
    }

    init(chartID: UUID?, start: LocalDate, methodRaw: String, title: String) {
        self.chartID = chartID
        self.start = start
        self.methodRaw = methodRaw
        self.title = title
    }

    init?(message: MSMessage) {
        guard let url = message.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == "cana", components.host == "cycle" else { return nil }
        let q = Dictionary((components.queryItems ?? []).map { ($0.name, $0.value ?? "") },
                           uniquingKeysWith: { a, _ in a })
        guard let start = q["start"].flatMap(LocalDate.init(string:)) else { return nil }
        self.start = start
        chartID = q["chart"].flatMap(UUID.init(uuidString:))
        methodRaw = q["method"] ?? ""
        title = q["title"] ?? "Cana chart"
    }

    var method: ChartMethod? { ChartMethod(rawValue: methodRaw) }
}

@MainActor
@Observable
final class MessagesModel {
    @ObservationIgnored weak var controller: MSMessagesAppViewController?
    @ObservationIgnored private let log = Logger(subsystem: "com.bismanautomations.cana", category: "messages")

    let session: ChartSession
    var style: MSMessagesAppPresentationStyle = .compact
    var selected: CycleBubblePayload?
    var includePDF: Bool {
        didSet { ChartSession.defaults.set(includePDF, forKey: Self.includePDFKey) }
    }

    static let includePDFKey = "cana.messages.includePDF"

    init(session: ChartSession = .shared) {
        self.session = session
        includePDF = ChartSession.defaults.object(forKey: Self.includePDFKey) as? Bool ?? true
    }

    /// Who can send: the wife and the husband, not a provider viewing shared cycles.
    var canSend: Bool {
        session.chart != nil && (session.role == .wife || session.role == .husband)
    }

    /// Newest first, skipping cycles with nothing charted.
    var cycles: [CycleRecord] {
        session.cycles.filter { $0.days.contains { $0.entry != nil } }.reversed()
    }

    /// The cycle a received bubble points at, if it's on a chart this account can see.
    var selectedCycle: CycleRecord? {
        guard let selected, let chart = session.chart,
              selected.chartID == nil || selected.chartID == chart.id else { return nil }
        return session.cycles.first { $0.start == selected.start }
    }

    func expand() { controller?.requestPresentationStyle(.expanded) }

    func printable(_ cycle: CycleRecord) -> PrintableCycle {
        PrintableCycle(session: session, cycle: cycle, providerName: nil)
    }

    /// Puts the chart bubble (and the PDF, if chosen) in the message field, ready to send.
    func send(_ cycle: CycleRecord) {
        guard canSend, let conversation = controller?.activeConversation else { return }
        let doc = printable(cycle)

        let renderer = ImageRenderer(content: ChartBubbleCard(doc: doc))
        renderer.scale = 3
        let layout = MSMessageTemplateLayout()
        layout.image = renderer.uiImage
        layout.caption = doc.title
        layout.subcaption = "\(doc.method.shortName) · \(doc.rangeText)"
        if cycle.isCurrent, let day = cycle.interpretation.cycleDay(of: session.today) {
            layout.trailingCaption = "Cycle day \(day)"
        }

        let payload = CycleBubblePayload(chartID: session.chart?.id, start: cycle.start,
                                         methodRaw: doc.method.rawValue, title: doc.title)
        let message = MSMessage(session: MSSession())
        message.layout = layout
        message.url = payload.url
        message.summaryText = "\(doc.title): \(doc.rangeText)"

        conversation.insert(message) { [log] error in
            if let error { log.error("Insert failed: \(error.localizedDescription, privacy: .public)") }
        }
        if includePDF, let file = TempFile.write(ChartPDF.render(doc), name: doc.fileName) {
            conversation.insertAttachment(file, withAlternateFilename: doc.fileName) { [log] error in
                if let error { log.error("Attaching the PDF failed: \(error.localizedDescription, privacy: .public)") }
            }
        }
        controller?.requestPresentationStyle(.compact)
    }
}
