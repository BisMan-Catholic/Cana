import CanaKit
import CloudKit
import CoreData
import SwiftUI

struct ShareHubView: View {
    @Environment(ChartSession.self) private var session
    @State private var errorText: String?
    @State private var working = false
    @State private var editingProvider: ProviderEditor.Target?
    @State private var sending = false
    @State private var revoking: CDCycleSnapshot?

    private var share: CKShare? { session.chart.flatMap { session.persistence.share(for: $0) } }

    var body: some View {
        List {
            spouseSection
            providersSection
            if !session.sentSnapshots.isEmpty {
                Section("Sent cycles") {
                    ForEach(session.sentSnapshots, id: \.objectID) { snapshot in
                        NavigationLink {
                            SnapshotDetailView(snapshot: snapshot)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(snapshot.title ?? "Cycle")
                                Text(sentDetail(snapshot)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button("Stop sharing", role: .destructive) { revoking = snapshot }
                        }
                        .contextMenu {
                            Button("Stop sharing and delete", role: .destructive) { revoking = snapshot }
                        }
                    }
                }
            }
        }
        .navigationTitle("Share")
        .sheet(item: $editingProvider) { target in
            NavigationStack { ProviderEditor(target: target) }
        }
        .sheet(isPresented: $sending) {
            NavigationStack { SendCycleView(initialCycle: nil) }
        }
        .alert("Sharing", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
        .confirmationDialog("Stop sharing this cycle?", isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } })) {
            Button("Stop sharing and delete", role: .destructive) {
                if let snapshot = revoking { Task { await SharingService.shared.revoke(snapshot) } }
            }
        } message: {
            Text("The provider will no longer see it in Cana. Emails you already sent aren't affected.")
        }
    }

    // MARK: Spouse

    @ViewBuilder
    private var spouseSection: some View {
        Section {
            if let chart = session.chart {
                if session.persistence.isFromSharedStore(chart) {
                    Label("\(session.role == .husband ? session.wifeName : session.husbandName) shared this chart with you.", systemImage: "person.2.fill")
                    Button("Manage sharing") { manage(chart) }
                } else if let share {
                    let others = share.participants.filter { $0.role != .owner }
                    if others.isEmpty {
                        Text("Invitation created — waiting for your spouse to accept.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(others, id: \.self) { p in
                        HStack {
                            Image(systemName: "person.crop.circle")
                            Text(name(of: p))
                            Spacer()
                            Text(status(of: p)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Button("Manage sharing") { manage(chart) }
                } else {
                    Text(session.role == .husband
                         ? "Invite \(session.wifeName) so you both chart from your own devices."
                         : "Invite \(session.husbandName) so he can chart with you from his own iPhone, iPad, Mac or Watch.")
                    Button {
                        manage(chart)
                    } label: {
                        Label("Invite with iCloud", systemImage: "person.badge.plus")
                    }
                    .disabled(working)
                }
            }
        } header: {
            Text("Your spouse")
        } footer: {
            Text("Your spouse joins with their own iCloud account and can view and edit the whole chart. Apple Health is only updated from the wife's iPhone.")
        }
    }

    private func manage(_ chart: CDChart) {
        working = true
        Task {
            defer { working = false }
            do {
                if !session.persistence.isFromSharedStore(chart) && chart.isSolo {
                    chart.isSolo = false
                    session.persistence.save()
                }
                try await SharingService.shared.presentCoupleSharing(for: chart)
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func name(of participant: CKShare.Participant) -> String {
        if let components = participant.userIdentity.nameComponents {
            let formatted = PersonNameComponentsFormatter().string(from: components)
            if !formatted.isEmpty { return formatted }
        }
        return participant.userIdentity.lookupInfo?.emailAddress ?? "Invited person"
    }

    private func status(of participant: CKShare.Participant) -> String {
        switch participant.acceptanceStatus {
        case .accepted: "Joined"
        case .pending: "Invited"
        case .removed: "Removed"
        default: ""
        }
    }

    // MARK: Providers

    private var providersSection: some View {
        Section {
            ForEach(session.chart?.providerObjects ?? [], id: \.objectID) { provider in
                Button {
                    editingProvider = .existing(provider)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(provider.name ?? "Provider").foregroundStyle(.primary)
                        Text([provider.kind.label, provider.email].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { session.deleteProvider(provider) }
                }
            }
            Button {
                editingProvider = .new
            } label: {
                Label("Add provider", systemImage: "plus")
            }
            Button {
                sending = true
            } label: {
                Label("Send a cycle to a provider", systemImage: "paperplane")
            }
            .disabled(session.cycles.isEmpty)
        } header: {
            Text("Providers")
        } footer: {
            Text("Cana makes a PDF of the cycle and opens an email to your provider. If they use Cana too, you can also share the cycle with them over iCloud, read-only.")
        }
    }

    private func sentDetail(_ s: CDCycleSnapshot) -> String {
        var parts: [String] = []
        if let name = s.providerName { parts.append("To \(name)") }
        if let date = s.createdAt { parts.append(date.formatted(date: .abbreviated, time: .omitted)) }
        if session.persistence.share(for: s) != nil { parts.append("Shared in Cana") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Provider editor

struct ProviderEditor: View {
    enum Target: Identifiable {
        case new
        case existing(CDProvider)
        var id: String {
            switch self {
            case .new: "new"
            case .existing(let p): p.objectID.uriRepresentation().absoluteString
            }
        }
    }

    @Environment(ChartSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let target: Target
    var onSave: ((CDProvider) -> Void)?

    @State private var name = ""
    @State private var email = ""
    @State private var practice = ""
    @State private var kind: ProviderKind = .instructor
    @State private var loaded = false

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && email.contains("@")
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name).capitalizedWords()
                TextField("Email", text: $email).emailField()
                TextField("Practice or center (optional)", text: $practice)
                Picker("Role", selection: $kind) {
                    ForEach(ProviderKind.allCases) { Text($0.label).tag($0) }
                }
            } footer: {
                Text("Saved with your chart, so your spouse sees the same providers.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle({ if case .new = target { return "New provider" } else { return "Provider" } }())
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(!isValid) }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if case .existing(let p) = target {
                name = p.name ?? ""
                email = p.email ?? ""
                practice = p.practice ?? ""
                kind = p.kind
            }
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        let e = email.trimmingCharacters(in: .whitespaces)
        let pr = practice.trimmingCharacters(in: .whitespaces)
        switch target {
        case .new:
            if let p = session.addProvider(name: n, email: e, practice: pr, kind: kind) { onSave?(p) }
        case .existing(let p):
            p.name = n
            p.email = e
            p.practice = pr.isEmpty ? nil : pr
            p.kind = kind
            session.persistence.save()
            session.reload()
            onSave?(p)
        }
        dismiss()
    }
}

// MARK: - Send a cycle

struct SendCycleView: View {
    @Environment(ChartSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let initialCycle: LocalDate?

    @State private var cycleStart: LocalDate?
    @State private var providerID: NSManagedObjectIDBox?
    @State private var shareInCana = false
    @State private var note = ""
    @State private var working = false
    @State private var errorText: String?
    @State private var addingProvider = false
    @State private var lookupFailed: (snapshot: CDCycleSnapshot, doc: PrintableCycle, pdf: Data)?

    private var providers: [CDProvider] { session.chart?.providerObjects ?? [] }
    private var provider: CDProvider? { providers.first { NSManagedObjectIDBox($0) == providerID } }
    private var cycle: CycleRecord? { session.cycles.first { $0.start == cycleStart } }

    var body: some View {
        Form {
            Section("Cycle") {
                Picker("Cycle", selection: $cycleStart) {
                    ForEach(session.cycles.reversed()) { c in
                        Text(c.title).tag(Optional(c.start))
                    }
                }
            }
            Section("Send to") {
                if providers.isEmpty {
                    Text("Add your provider's name and email first.").foregroundStyle(.secondary)
                } else {
                    Picker("Provider", selection: $providerID) {
                        Text("Choose…").tag(NSManagedObjectIDBox?.none)
                        ForEach(providers, id: \.objectID) { p in
                            Text("\(p.name ?? "Provider") — \(p.email ?? "")").tag(Optional(NSManagedObjectIDBox(p)))
                        }
                    }
                }
                Button {
                    addingProvider = true
                } label: {
                    Label("Add provider", systemImage: "plus")
                }
            }
            Section {
                Toggle("Also share in Cana over iCloud", isOn: $shareInCana)
            } footer: {
                Text("For providers who use Cana: they see this cycle read-only, never the rest of your chart. You can stop sharing any time.")
            }
            Section("Message (optional)") {
                TextField("Add a note for your provider", text: $note, axis: .vertical)
                    .lineLimit(2...6)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Send a cycle")
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                if working {
                    ProgressView()
                } else {
                    Button("Create PDF & Email") { Task { await send() } }
                        .disabled(cycle == nil || provider == nil)
                }
            }
        }
        .sheet(isPresented: $addingProvider) {
            NavigationStack {
                ProviderEditor(target: .new) { p in providerID = NSManagedObjectIDBox(p) }
            }
        }
        .alert("Couldn't send", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
        .alert("No iCloud account for this email", isPresented: Binding(get: { lookupFailed != nil }, set: { if !$0 { lookupFailed = nil } })) {
            Button("Share with a link") {
                guard let pending = lookupFailed else { return }
                Task {
                    let url = try? await SharingService.shared.shareSnapshot(pending.snapshot, email: nil, access: .anyoneWithLink)
                    compose(pending.doc, pdf: pending.pdf, link: url)
                }
            }
            Button("Email the PDF only") {
                guard let pending = lookupFailed else { return }
                compose(pending.doc, pdf: pending.pdf, link: nil)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(provider?.email ?? "This address") isn't an Apple Account. You can share a read-only link instead (anyone who has the link and Cana can view this cycle), or just email the PDF.")
        }
        .onAppear {
            if cycleStart == nil { cycleStart = initialCycle ?? session.currentCycle?.start }
            if providerID == nil, providers.count == 1, let only = providers.first { providerID = NSManagedObjectIDBox(only) }
        }
    }

    private func send() async {
        guard let cycle, let provider else { return }
        working = true
        defer { working = false }
        let doc = PrintableCycle(session: session, cycle: cycle, providerName: provider.name)
        let pdf = ChartPDF.render(doc)
        do {
            let snapshot = try SharingService.shared.makeSnapshot(of: doc, pdf: pdf, provider: provider, session: session)
            var link: URL?
            if shareInCana {
                do {
                    link = try await SharingService.shared.shareSnapshot(snapshot, email: provider.email, access: .emailOnly)
                } catch SharingService.SharingError.providerNotFound {
                    lookupFailed = (snapshot, doc, pdf)
                    return
                }
            }
            compose(doc, pdf: pdf, link: link)
        } catch {
            // Saving the sent copy failed (e.g. iCloud off): still let them email the PDF.
            errorText = error.localizedDescription
            compose(doc, pdf: pdf, link: nil)
        }
    }

    private func compose(_ doc: PrintableCycle, pdf: Data, link: URL?) {
        let greeting = provider?.name.map { "Hello \($0)," } ?? "Hello,"
        var body = """
        \(greeting)

        Attached is our \(doc.method.displayName) chart for the cycle \(doc.rangeText).
        """
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { body += "\n\n\(trimmed)" }
        if let link {
            body += "\n\nIf you use the Cana app, you can also open this cycle there (read-only):\n\(link.absoluteString)"
        }
        let names = [session.chart?.wifeName, session.chart?.husbandName].compactMap { $0 }.filter { !$0.isEmpty }
        body += "\n\nThank you,\n\(names.joined(separator: " & "))\n\nSent from Cana"

        Mailer.compose(OutgoingEmail(
            to: [provider?.email].compactMap { $0 },
            subject: "\(doc.title) — cycle from \(doc.cycle.start.mediumLabel)",
            body: body,
            attachments: [
                EmailAttachment(data: pdf, mimeType: "application/pdf", fileName: doc.fileName),
                EmailAttachment(data: Data(doc.csv.utf8), mimeType: "text/csv",
                                fileName: doc.fileName.replacingOccurrences(of: ".pdf", with: ".csv")),
            ]))
        dismiss()
    }
}

/// Hashable wrapper so Core Data objects can be picker selections.
struct NSManagedObjectIDBox: Hashable {
    let id: NSManagedObjectID
    init(_ object: NSManagedObject) { id = object.objectID }
}
