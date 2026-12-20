import Foundation

/// Parses Exteragram-style .plugin headers without executing plugin code.
/// Parsing never executes source; Python execution is handled separately by the opt-in runtime.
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
        public let requestedCapabilities: Set<S1lentGramPluginCapability>

        private enum CodingKeys: String, CodingKey {
            case id, name, version, author, summary, appVersion, sdkVersion, requestedCapabilities
        }

        public init(
            id: String,
            name: String,
            version: String,
            author: String,
            summary: String,
            appVersion: String?,
            sdkVersion: String?,
            requestedCapabilities: Set<S1lentGramPluginCapability> = []
        ) {
            self.id = id
            self.name = name
            self.version = version
            self.author = author
            self.summary = summary
            self.appVersion = appVersion
            self.sdkVersion = sdkVersion
            self.requestedCapabilities = requestedCapabilities
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.id = try container.decode(String.self, forKey: .id)
            self.name = try container.decode(String.self, forKey: .name)
            self.version = try container.decode(String.self, forKey: .version)
            self.author = try container.decode(String.self, forKey: .author)
            self.summary = try container.decode(String.self, forKey: .summary)
            self.appVersion = try container.decodeIfPresent(String.self, forKey: .appVersion)
            self.sdkVersion = try container.decodeIfPresent(String.self, forKey: .sdkVersion)
            // Backward compatible with plugin records created before capability metadata existed.
            self.requestedCapabilities = try container.decodeIfPresent(
                Set<S1lentGramPluginCapability>.self,
                forKey: .requestedCapabilities
            ) ?? []
        }
    }

    public enum ImportError: Error {
        case fileTooLarge, unreadableText, missingIdentifier, invalidIdentifier, missingName, unsupportedFileType
        case unsupportedCapability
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

        var requestedCapabilities = Set<S1lentGramPluginCapability>()
        if let permissions = value("permissions"), !permissions.isEmpty {
            for rawPermission in permissions.split(separator: ",") {
                let permission = rawPermission.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let capability = S1lentGramPluginCapability(rawValue: permission) else {
                    throw ImportError.unsupportedCapability
                }
                requestedCapabilities.insert(capability)
            }
        }

        return Manifest(
            id: id, name: name, version: value("version") ?? "0.0.0",
            author: value("author") ?? "Unknown", summary: value("description") ?? "",
            appVersion: value("app_version"), sdkVersion: value("sdk_version"),
            requestedCapabilities: requestedCapabilities
        )
    }
}
