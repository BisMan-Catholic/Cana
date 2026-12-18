import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Settings › About Cana: version, helpful links and a little background. Shared by the
/// iPhone, iPad and Mac apps.
struct AboutView: View {
    private static let appStoreID = "6846154798"
    private static let repo = "https://github.com/BisMan-Catholic/Cana"

    @State private var account = "Checking…"

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }
    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }
    private var system: String {
        #if os(iOS)
        "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        #else
        "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"
        #endif
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    Image("Logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 88, height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityHidden(true)
                    Text("Cana").font(.title2.bold())
                    Text("Version \(version) (\(build))")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text("Natural Family Planning charting for couples.")
                        .font(.footnote).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("This Device") {
                LabeledContent("Version", value: version)
                LabeledContent("Build", value: build)
                LabeledContent("iCloud", value: account)
                LabeledContent("System", value: system)
            }

            Section("Help & Feedback") {
                Link(destination: URL(string: "\(Self.repo)/blob/main/README.md#getting-started")!) {
                    Label("How to Use Cana", systemImage: "questionmark.circle")
                }
                Link(destination: URL(string: "\(Self.repo)/releases")!) {
                    Label("What's New", systemImage: "sparkles")
                }
                Link(destination: URL(string: "\(Self.repo)/issues/new?body=" + feedbackBody)!) {
                    Label("Report a Problem or Suggest an Idea", systemImage: "exclamationmark.bubble")
                }
                Link(destination: URL(string: "https://apps.apple.com/app/id\(Self.appStoreID)?action=write-review")!) {
                    Label("Rate Cana", systemImage: "star")
                }
                ShareLink(item: URL(string: "https://apps.apple.com/app/id\(Self.appStoreID)")!,
                          message: Text("We chart our cycles together with Cana. It's free:")) {
                    Label("Tell a Friend", systemImage: "square.and.arrow.up")
                }
            }

            Section {
                Link(destination: AppConfig.privacyPolicyURL) {
                    Label("Privacy Policy", systemImage: "hand.raised")
                }
                Link(destination: URL(string: Self.repo)!) {
                    Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right")
                }
            } header: {
                Text("Privacy")
            } footer: {
                Text("Your chart is stored only in your iCloud account and the accounts you share it with, and in Apple Health on the wife's iPhone if she turns that on. Cana has no servers, no ads and no tracking, and the developer can't see your data.")
            }

            Section {
                Text("Cana is named for the wedding at Cana, where Jesus worked his first miracle at a marriage feast. The icon's crescent stands for the cycle, the heart for your marriage and the sprout for new life.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("About the Name")
            } footer: {
                Text("Made by Bisman Automations · Free, with no in-app purchases")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("About")
        .task { account = await SyncStatusView.accountStatus() }
    }

    /// Prefills a GitHub issue with the version, so reports say which build they're about.
    private var feedbackBody: String {
        let text = "\n\n---\nCana \(version) (\(build)), \(system)"
        return text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
    }
}
