import CanaKit
import SwiftUI

extension View {
    func decimalKeyboard() -> some View {
        #if os(iOS)
        return self.keyboardType(.decimalPad)
        #else
        return self
        #endif
    }

    func emailField() -> some View {
        #if os(iOS)
        return self.keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        return self.autocorrectionDisabled()
        #endif
    }

    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        return self.navigationBarTitleDisplayMode(.inline)
        #else
        return self
        #endif
    }

    func capitalizedWords() -> some View {
        #if os(iOS)
        return self.textInputAutocapitalization(.words)
        #else
        return self
        #endif
    }
}

/// Exported files (chart PDFs, CSVs and email attachments) on their way to the
/// share sheet, Mail or a save panel. They live in the app's temporary folder,
/// protected while the device is locked, and are deleted once the share sheet
/// or save panel closes, and on the next launch for anything left behind.
enum TempFile {
    /// Files for the share sheet and save panel.
    static let exportFolder = "cana-export"
    /// Attachments for Mail and the email share sheet.
    static let outgoingFolder = "cana-outgoing"
    private static let folders = [exportFolder, outgoingFolder]

    static func directory(_ folder: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(folder, isDirectory: true)
    }

    /// Writes data to a temporary file with a readable name (for sharing and export).
    /// The name is cleaned first, so a title can't put the file anywhere else.
    static func write(_ data: Data, name: String, folder: String = exportFolder, fallbackName: String = "Cana export") -> URL? {
        let dir = directory(folder)
        var attributes: [FileAttributeKey: Any] = [:]
        #if os(iOS)
        attributes[.protectionKey] = FileProtectionType.completeUnlessOpen
        #endif
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: attributes)
        let url = dir.appendingPathComponent(ExportFileName.sanitize(name, fallback: fallbackName), isDirectory: false)
        guard isInside(url, dir) else { return nil }
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
        options.insert(.completeFileProtectionUnlessOpen)
        #endif
        do {
            try data.write(to: url, options: options)
            return url
        } catch {
            return nil
        }
    }

    /// Deletes an exported file once it's been shared or saved. Only files in
    /// Cana's own export folders are touched.
    static func remove(_ url: URL) {
        guard folders.contains(where: { isInside(url, directory($0)) }) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Deletes exported files left from earlier shares: all of them when the app
    /// launches, or only older ones where a share may still be in progress (the
    /// iMessage app, whose attachment waits in the message field).
    static func removeLeftovers(olderThan age: TimeInterval = 0) {
        let fm = FileManager.default
        let cutoff = Date().addingTimeInterval(-age)
        for folder in folders {
            let dir = directory(folder)
            guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { continue }
            for file in files {
                let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                if age <= 0 || modified < cutoff { try? fm.removeItem(at: file) }
            }
        }
    }

    private static func isInside(_ url: URL, _ dir: URL) -> Bool {
        url.standardizedFileURL.deletingLastPathComponent().path == dir.standardizedFileURL.path
    }
}

/// A rounded card used on the Today screen.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
    }
}
