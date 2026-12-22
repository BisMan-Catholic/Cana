import CloudKit
import SwiftUI

/// Settings › iCloud Sync: the latest iCloud setup, import and export results for this
/// device's chart and the one shared with it, to check that syncing works or explain why
/// it doesn't.
struct SyncStatusView: View {
    @ObservedObject private var status = PersistenceController.shared.syncStatus
    @State private var account = "Checking…"
    @State private var syncing = false
    @State private var result: SyncResult?

    private struct SyncResult {
        let message: String
        let succeeded: Bool
    }

    var body: some View {
        Form {
            Section("Account") {
                LabeledContent("iCloud", value: account)
            }
            Section {
                LabeledContent("Last synced") {
                    if let date = status.lastSynced {
                        TimelineView(.periodic(from: .now, by: 30)) { _ in
                            Text(date, format: .relative(presentation: .named))
                        }
                    } else {
                        Text("Not yet")
                    }
                }
                Button {
                    Task { await syncNow() }
                } label: {
                    HStack {
                        Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        if syncing || status.isSyncing { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(syncing)
                if let result {
                    Label(result.message, systemImage: result.succeeded ? "checkmark.circle.fill" : "info.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Cana syncs on its own: it sends your changes as you make them, and gets new ones when iCloud has them and when you open Cana. Sync Now sends anything still waiting on this device and shows what iCloud reports.")
            }
            Section {
                if status.sorted.isEmpty {
                    Text("No sync activity yet. Keep Cana open for a moment.")
                        .foregroundStyle(.secondary)
                }
                ForEach(status.sorted) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: entry.succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(entry.succeeded ? .green : .orange)
                            Text("\(entry.store) \(entry.type)").font(.body.weight(.medium))
                            Spacer()
                            Text(entry.date, style: .relative).font(.caption).foregroundStyle(.secondary)
                        }
                        if let error = entry.error {
                            Text(error).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("Recent activity")
            } footer: {
                Text("Private is the chart this iCloud account owns; Shared is a chart your spouse or a provider shared with you. If syncing or sharing fails, take a screenshot of this screen. It shows what iCloud reported.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("iCloud Sync")
        .task { account = await Self.accountStatus() }
    }

    private func syncNow() async {
        syncing = true
        result = nil
        let outcome = await PersistenceController.shared.syncNow()
        syncing = false
        account = await Self.accountStatus()
        switch outcome {
        case .synced(let entry):
            result = entry.succeeded
                ? SyncResult(message: "Synced with iCloud.", succeeded: true)
                : SyncResult(message: "iCloud reported a problem. It's listed under Recent activity.", succeeded: false)
        case .waiting:
            result = SyncResult(message: "Your changes are saved. iCloud hasn't taken them yet and will send them as soon as it can.", succeeded: false)
        case .upToDate:
            result = SyncResult(message: "Nothing was waiting to send, and iCloud didn't report anything new. Changes from your other devices come through on their own, and also when you open Cana again.", succeeded: true)
        case .unavailable(let reason):
            result = SyncResult(message: reason, succeeded: false)
        }
    }

    static func accountStatus() async -> String {
        let status = try? await PersistenceController.shared.ckContainer.accountStatus()
        return switch status {
        case .available: "Signed in"
        case .noAccount: "Not signed in"
        case .restricted: "Restricted"
        case .temporarilyUnavailable: "Temporarily unavailable"
        default: "Unknown"
        }
    }
}
