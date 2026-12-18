import Foundation

/// Parses Exteragram-style .plugin headers without executing plugin code.
/// Python/DEX payloads are treated as inert text on iOS.
public enum S1lentGramPluginImporter {
    public static let maximumFileSize = 2 * 1024 * 1024

    public struct Manifest: Codable, Equatable, Sendable {
        public let id: String
        public let name: String
        public let version: String
        public let author: String
        public let summary: String
        public let appVersion: String?
        public let sdkVersion: String?
    }

    public enum ImportError: Error {
        case fileTooLarge, unreadableText, missingIdentifier, invalidIdentifier, missingName, unsupportedFileType
    }

    public static func parse(data: Data) throws -> Manifest {
        guard data.count <= maximumFileSize else { throw ImportError.fileTooLarge }
        guard let source = String(data: data, encoding: .utf8), !source.contains("\u{0}") else {
            throw ImportError.unreadableText
        }

        func value(_ key: String) -> String? {
            let escaped = NSRegularExpression.escapedPattern(for: key)
            let pattern = #"(?m)^\s*__"# + escaped + #"__\s*=\s*['"]([^'"\r\n]*)['"]"#
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)),
                  let range = Range(match.range(at: 1), in: source) else { return nil }
            return String(source[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard let id = value("id"), !id.isEmpty else { throw ImportError.missingIdentifier }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard id.unicodeScalars.allSatisfy({ allowed.contains($0) }), id.count <= 80 else {
            throw ImportError.invalidIdentifier
        }
        guard let name = value("name"), !name.isEmpty else { throw ImportError.missingName }

        return Manifest(
            id: id, name: name, version: value("version") ?? "0.0.0",
            author: value("author") ?? "Unknown", summary: value("description") ?? "",
            appVersion: value("app_version"), sdkVersion: value("sdk_version")
        )
    }
}
