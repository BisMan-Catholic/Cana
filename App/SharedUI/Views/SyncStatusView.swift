import CloudKit
import SwiftUI

/// Settings › iCloud Sync: the latest iCloud setup, import and export results for this
/// device's chart and the one shared with it, to check that syncing works or explain why
/// it doesn't.
struct SyncStatusView: View {
    @ObservedObject private var status = PersistenceController.shared.syncStatus
    @State private var account = "Checking…"

    var body: some View {
        Form {
            Section("Account") {
                LabeledContent("iCloud", value: account)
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
