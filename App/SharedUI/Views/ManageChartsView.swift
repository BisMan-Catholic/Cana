import CanaKit
import CoreData
import SwiftUI

/// Every chart this account can open: switch between them, rename one, merge
/// one into another, or delete (or leave) one.
struct ManageChartsView: View {
    @Environment(ChartSession.self) private var session
    @State private var merging: CDChart?
    @State private var removing: CDChart?
    @State private var renaming: CDChart?
    @State private var newName = ""
    @State private var working = false
    @State private var errorText: String?

    var body: some View {
        Form {
            Section {
                ForEach(session.availableCharts, id: \.objectID) { chart in
                    row(chart)
                }
            } footer: {
                if session.availableCharts.count > 1 {
                    Text("Ended up with two charts for the same cycles? Merge one into the other so you both chart in one place.")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Charts")
        .disabled(working)
        .overlay { if working { ProgressView() } }
        .sheet(item: Binding(get: { merging.map(ChartRef.init) }, set: { merging = $0?.chart })) { ref in
            NavigationStack { MergeChartsView(source: ref.chart) }
        }
        .confirmationDialog(removing.map(removeTitle) ?? "", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { chart in
            Button(session.removal(for: chart) == .leave ? "Leave Chart" : "Delete Chart", role: .destructive) {
                remove(chart)
            }
            Button("Cancel", role: .cancel) {}
        } message: { chart in
            Text(removeMessage(chart))
        }
        .alert("Rename Chart", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { chart in
            TextField("Chart name", text: $newName, prompt: Text(chart.defaultTitle))
            Button("Save") { session.renameChart(chart, to: newName) }
            Button("Cancel", role: .cancel) {}
        } message: { chart in
            Text("Leave it blank to call it \(chart.defaultTitle). Your spouse sees the same name.")
        }
        .alert("Couldn't remove the chart", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func row(_ chart: CDChart) -> some View {
        let isActive = chart.objectID == session.chart?.objectID
        let others = session.availableCharts.filter { session.canMerge(chart, into: $0) }
        return HStack(alignment: .firstTextBaseline) {
            Button {
                session.selectChart(chart)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(chart.displayTitle).foregroundStyle(.primary)
                    Text(session.sharingLabel(for: chart)).font(.footnote).foregroundStyle(.secondary)
                    Text(session.summary(of: chart)).font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isActive {
                Image(systemName: "checkmark").foregroundStyle(Theme.teal)
                    .accessibilityLabel("In use")
            }
            Menu {
                if !isActive {
                    Button("Use This Chart", systemImage: "checkmark.circle") { session.selectChart(chart) }
                }
                if session.canRename(chart) {
                    Button("Rename…", systemImage: "pencil") {
                        newName = chart.name ?? ""
                        renaming = chart
                    }
                }
                if !others.isEmpty {
                    Button("Merge Into Another Chart…", systemImage: "arrow.triangle.merge") { merging = chart }
                }
                Button(session.removal(for: chart) == .leave ? "Leave Chart…" : "Delete Chart…",
                       systemImage: session.removal(for: chart) == .leave ? "rectangle.portrait.and.arrow.right" : "trash",
                       role: .destructive) {
                    removing = chart
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .accessibilityLabel("Options for \(chart.displayTitle)")
            }
            .menuIndicator(.hidden)
            .buttonStyle(.borderless)
            .fixedSize()
        }
    }

    private func removeTitle(_ chart: CDChart) -> String {
        session.removal(for: chart) == .leave ? "Leave \(chart.displayTitle)?" : "Delete \(chart.displayTitle)?"
    }

    private func removeMessage(_ chart: CDChart) -> String {
        switch session.removal(for: chart) {
        case .delete:
            "This deletes the chart and everything charted in it from this account's devices and iCloud. This can't be undone."
        case .deleteShared:
            "This deletes the chart for you and your spouse, along with everything charted in it. This can't be undone. To keep the days, merge it into another chart instead."
        case .leave:
            "The chart is removed from this account. Whoever shared it keeps it, and can invite you again."
        }
    }

    private func remove(_ chart: CDChart) {
        working = true
        Task {
            do {
                try await session.removeChart(chart)
            } catch {
                errorText = error.localizedDescription
            }
            working = false
        }
    }
}

/// Identifiable wrapper so a chart can drive a sheet.
private struct ChartRef: Identifiable {
    let chart: CDChart
    var id: NSManagedObjectID { chart.objectID }
}

/// Merges one chart's days into another, then removes the first chart.
struct MergeChartsView: View {
    @Environment(ChartSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let source: CDChart
    @State private var targetID: NSManagedObjectID?
    @State private var working = false
    @State private var errorText: String?

    private var targets: [CDChart] {
        session.availableCharts.filter { session.canMerge(source, into: $0) }
    }

    private var target: CDChart? {
        targets.first { $0.objectID == targetID }
    }

    var body: some View {
        Form {
            Section("Merge") {
                LabeledContent(source.displayTitle, value: session.sharingLabel(for: source))
                Text(session.summary(of: source)).font(.footnote).foregroundStyle(.secondary)
            }
            Section {
                Picker("Into", selection: $targetID) {
                    ForEach(targets, id: \.objectID) { chart in
                        Text("\(chart.displayTitle) (\(session.sharingLabel(for: chart)))").tag(Optional(chart.objectID))
                    }
                }
                if let target { Text(session.summary(of: target)).font(.footnote).foregroundStyle(.secondary) }
            }
            if let target {
                Section("What happens") {
                    ForEach(outcome(into: target), id: \.self) { Text($0) }
                }
            }
            if let errorText {
                Section { Text(errorText).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Merge Charts")
        .disabled(working)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                if working {
                    ProgressView()
                } else {
                    Button("Merge") { merge() }.disabled(target == nil)
                }
            }
        }
        .onAppear {
            guard targetID == nil else { return }
            // A chart shared between the couple is the one both spouses already see.
            targetID = (targets.first { session.persistence.isShared($0) } ?? targets.first)?.objectID
        }
    }

    private func outcome(into target: CDChart) -> [String] {
        let preview = session.mergePreview(source, into: target)
        var lines: [String] = []
        lines.append(preview.newDays == 1 ? "1 day is added." : "\(preview.newDays) days are added.")
        if preview.combinedDays > 0 {
            let days = preview.combinedDays == 1 ? "1 day both charts have is" : "\(preview.combinedDays) days both charts have are"
            lines.append("\(days) combined. Where both recorded the same sign, the reading saved last is kept, and signs only one chart has are added.")
        }
        if preview.methodsDiffer {
            lines.append("The merged chart keeps its method, \(target.method.displayName).")
        }
        switch session.removal(for: source) {
        case .delete:
            lines.append("Then \(source.displayTitle) (\(session.sharingLabel(for: source).lowercased())) is deleted.")
        case .deleteShared:
            lines.append("Then \(source.displayTitle) is deleted for you and your spouse.")
        case .leave:
            lines.append("Then you leave \(source.displayTitle). Whoever shared it keeps their copy.")
        }
        return lines
    }

    private func merge() {
        guard let target else { return }
        working = true
        errorText = nil
        Task {
            do {
                try await session.merge(source, into: target)
                dismiss()
            } catch {
                errorText = "Couldn't merge: \(error.localizedDescription)"
            }
            working = false
        }
    }
}

/// Offers to merge when this account started its own chart and then joined
/// the one a spouse shared.
struct DuplicateChartsAlert: ViewModifier {
    @Environment(ChartSession.self) private var session
    @State private var working = false
    @State private var errorText: String?

    func body(content: Content) -> some View {
        content
            .alert("You have two charts", isPresented: Binding(
                get: { session.duplicateSuggestion != nil && !working && errorText == nil },
                set: { _ in }), presenting: session.duplicateSuggestion) { suggestion in
                Button("Merge") { merge(suggestion) }
                Button("Keep Both", role: .cancel) { session.keepBoth(suggestion) }
            } message: { suggestion in
                Text(message(suggestion))
            }
            .alert("Couldn't merge the charts", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text((errorText ?? "") + " You can try again in Settings › Manage Charts.")
            }
    }

    private func message(_ s: DuplicateChartSuggestion) -> String {
        let count = session.dayEntries(of: s.source).count
        let days = count == 1 ? "its 1 day" : "its \(count) days"
        return "You started \(s.source.displayTitle) on this account, and your spouse shared \(s.target.displayTitle) with you. Merge your chart and \(days) into the shared one, so you both chart in one place? You can also do this later in Settings › Manage Charts."
    }

    private func merge(_ suggestion: DuplicateChartSuggestion) {
        working = true
        Task {
            do {
                try await session.merge(suggestion.source, into: suggestion.target)
            } catch {
                errorText = error.localizedDescription
                // Don't offer the same pair again right away; Settings still can.
                session.keepBoth(suggestion)
            }
            working = false
        }
    }
}
