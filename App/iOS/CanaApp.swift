import CloudKit
import SwiftUI
import UIKit

@main
struct CanaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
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
            if let scene = ScreenshotMode.scene, scene.hasPrefix("messages") {
                MessagesScreenshotView(scene: scene)
                    .environment(session)
            } else {
                RootView()
                    .environment(session)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                session.reload()
                Task { await session.refreshIdentity() }
            case .background:
                HealthSync.scheduleBackgroundRefresh()
            default:
                break
            }
        }
        .backgroundTask(.appRefresh(HealthSync.refreshTaskID)) {
            // Catch up on days the husband charted while Cana was closed.
            await MainActor.run { ChartSession.shared.reload() }
            await HealthSync.shared.syncNow(from: ChartSession.shared)
            await MainActor.run { HealthSync.scheduleBackgroundRefresh() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // CloudKit pushes wake the app so the spouse's changes arrive quickly.
        application.registerForRemoteNotifications()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// Receives iCloud share invitations (the spouse's chart, or a cycle shared with a provider).
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            Task { @MainActor in await SharingService.shared.accept(metadata) }
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        Task { @MainActor in await SharingService.shared.accept(cloudKitShareMetadata) }
    }
}
