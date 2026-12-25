import Foundation

/// Safe file names for exported charts and cycles.
///
/// Titles come from the couple, from a spouse on a shared chart, or from whoever
/// sent a cycle. A title can hold anything, so before it names a file it loses
/// path separators, control and formatting characters and leading dots, and is
/// shortened. A file named this way always stays in the folder it's written to.
public enum ExportFileName {
    /// The longest name kept before the extension.
    public static let maxLength = 80

    /// The longest extension kept, without its dot.
    static let maxExtensionLength = 8

    /// A safe version of `fileName` (name and extension). The extension is kept
    /// when it's letters and digits only; otherwise the whole name is cleaned as
    /// one. When nothing usable is left of the name, `fallback` is used instead.
    public static func sanitize(_ fileName: String, fallback: String = "Cana export") -> String {
        let (base, ext) = split(fileName)
        let safeBase = clean(base) ?? clean(fallback) ?? "Cana export"
        guard let ext else { return safeBase }
        return "\(safeBase).\(ext)"
    }

    /// The name and the extension, when the part after the last dot is a plain
    /// extension like "pdf" or "csv".
    static func split(_ fileName: String) -> (base: String, ext: String?) {
        guard let dot = fileName.lastIndex(of: ".") else { return (fileName, nil) }
        let ext = fileName[fileName.index(after: dot)...]
        guard !ext.isEmpty, ext.count <= maxExtensionLength,
              ext.unicodeScalars.allSatisfy({ $0.isASCII && CharacterSet.alphanumerics.contains($0) })
        else { return (fileName, nil) }
        return (String(fileName[..<dot]), ext.lowercased())
    }

    /// The name with anything unsafe taken out, or nil when nothing is left.
    static func clean(_ name: String) -> String? {
        var scalars = String.UnicodeScalarView()
        for scalar in name.unicodeScalars {
            switch scalar {
            case "/", "\\", ":":
                // Path separators on Apple platforms (":" in older Finder names).
                scalars.append("-")
            case _ where CharacterSet.controlCharacters.contains(scalar),
                 _ where CharacterSet.newlines.contains(scalar),
                 _ where CharacterSet.illegalCharacters.contains(scalar):
                // Control and formatting characters (like right-to-left overrides)
                // become a space, so words don't run together.
                scalars.append(" ")
            default:
                scalars.append(scalar)
            }
        }
        // One space between words, and no leading dots or spaces, so the file is
        // never hidden and never "." or "..".
        var text = String(scalars)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        text = String(text.drop(while: { $0 == "." || $0 == " " }))
        text = String(text.prefix(maxLength))
        while let last = text.last, last == "." || last == " " {
            text.removeLast()
        }
        return text.isEmpty ? nil : text
    }
}
