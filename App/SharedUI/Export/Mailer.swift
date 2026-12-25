import Foundation
#if os(iOS)
import MessageUI
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct EmailAttachment {
    let data: Data
    let mimeType: String
    let fileName: String
}

struct OutgoingEmail {
    var to: [String]
    var subject: String
    var body: String
    var attachments: [EmailAttachment]
}

/// Opens a prefilled email: Mail's compose sheet on iPhone/iPad, the default
/// mail app on the Mac. Falls back to the share sheet when Mail isn't set up.
@MainActor
enum Mailer {
    /// The attachments as protected temporary files, for the share sheet or the
    /// Mac's mail app. The share sheet deletes them when it closes; files handed
    /// to the Mac's mail app are deleted on the next launch.
    static func temporaryFiles(for attachments: [EmailAttachment]) -> [URL] {
        attachments.compactMap { a in
            TempFile.write(a.data, name: a.fileName, folder: TempFile.outgoingFolder, fallbackName: "Cana attachment")
        }
    }

    #if os(iOS)
    private final class Delegate: NSObject, MFMailComposeViewControllerDelegate {
        static let shared = Delegate()
        nonisolated func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            MainActor.assumeIsolated { controller.dismiss(animated: true) }
        }
    }

    static func compose(_ email: OutgoingEmail) {
        guard let presenter = UIApplication.topViewController else { return }
        if MFMailComposeViewController.canSendMail() {
            let vc = MFMailComposeViewController()
            vc.mailComposeDelegate = Delegate.shared
            vc.setToRecipients(email.to)
            vc.setSubject(email.subject)
            vc.setMessageBody(email.body, isHTML: false)
            for a in email.attachments {
                vc.addAttachmentData(a.data, mimeType: a.mimeType, fileName: a.fileName)
            }
            presenter.present(vc, animated: true)
        } else {
            let files = temporaryFiles(for: email.attachments)
            let items: [Any] = [email.body] + files
            let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
            vc.completionWithItemsHandler = { _, _, _, _ in for file in files { TempFile.remove(file) } }
            vc.popoverPresentationController?.sourceView = presenter.view
            vc.popoverPresentationController?.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
            presenter.present(vc, animated: true)
        }
    }
    #elseif os(macOS)
    static func compose(_ email: OutgoingEmail) {
        let urls = temporaryFiles(for: email.attachments)
        guard let service = NSSharingService(named: .composeEmail) else {
            NSWorkspace.shared.activateFileViewerSelecting(urls)
            return
        }
        service.recipients = email.to
        service.subject = email.subject
        service.perform(withItems: [email.body as NSString] + urls.map { $0 as NSURL })
    }
    #endif
}

#if os(iOS)
extension UIApplication {
    /// The view controller currently on top, for presenting UIKit sheets from SwiftUI.
    static var topViewController: UIViewController? {
        let scenes = shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
#endif
