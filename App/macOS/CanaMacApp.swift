import AppKit
import CloudKit
import SwiftUI

@main
struct CanaMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = ChartSession.shared

    init() {
        // Chart PDFs and CSVs from earlier shares that weren't cleaned up when their sheet closed.
        TempFile.removeLeftovers()
        if ScreenshotMode.isActive {
            MainActor.assumeIsolated { ScreenshotMode.seed(ChartSession.shared) }
        }
        if SchemaSetup.isActive {
            Task { @MainActor in exit(await SchemaSetup.run() ? 0 : 1) }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .frame(minWidth: 760, minHeight: 560)
                // A widget link (the plus on today's stamp) goes to the open window
                // instead of opening a second one.
                .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                session.reload()
                Task { await session.refreshIdentity() }
            }
        }
    }
}

final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.registerForRemoteNotifications()
    }

    func application(_ application: NSApplication, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        Task { @MainActor in await SharingService.shared.accept(metadata) }
    }
}
