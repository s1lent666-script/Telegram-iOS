import Foundation

/// Parses Exteragram-style .plugin metadata without executing plugin code.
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
        public let icon: String?
        public let requirements: [String]
        public let categories: [String]
        public let requestedCapabilities: Set<S1lentGramPluginCapability>

        private enum CodingKeys: String, CodingKey {
            case id, name, version, author, summary, appVersion, sdkVersion
            case icon, requirements, categories, requestedCapabilities
        }

        public init(
            id: String, name: String, version: String, author: String, summary: String,
            appVersion: String?, sdkVersion: String?, icon: String? = nil,
            requirements: [String] = [], categories: [String] = [],
            requestedCapabilities: Set<S1lentGramPluginCapability> = []
        ) {
            self.id = id
            self.name = name
            self.version = version
            self.author = author
            self.summary = summary
            self.appVersion = appVersion
            self.sdkVersion = sdkVersion
            self.icon = icon
            self.requirements = requirements
            self.categories = categories
            self.requestedCapabilities = requestedCapabilities
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.id = try container.decode(String.self, forKey: .id)
            self.name = try container.decode(String.self, forKey: .name)
            self.version = try container.decodeIfPresent(String.self, forKey: .version) ?? "1.0"
            self.author = try container.decodeIfPresent(String.self, forKey: .author) ?? "Unknown"
            self.summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
            self.appVersion = try container.decodeIfPresent(String.self, forKey: .appVersion)
            self.sdkVersion = try container.decodeIfPresent(String.self, forKey: .sdkVersion)
            self.icon = try container.decodeIfPresent(String.self, forKey: .icon)
            self.requirements = try container.decodeIfPresent([String].self, forKey: .requirements) ?? []
            self.categories = try container.decodeIfPresent([String].self, forKey: .categories) ?? []
            self.requestedCapabilities = try container.decodeIfPresent(
                Set<S1lentGramPluginCapability>.self, forKey: .requestedCapabilities
            ) ?? []
        }
    }

    public enum ImportError: Error {
        case fileTooLarge, unreadableText, missingIdentifier, invalidIdentifier, missingName
        case unsupportedFileType, unsupportedCapability
    }

    public static func parse(data: Data) throws -> Manifest {
        guard data.count <= maximumFileSize else { throw ImportError.fileTooLarge }
        guard let source = String(data: data, encoding: .utf8), !source.contains("\u{0}") else {
            throw ImportError.unreadableText
        }

        func stringValue(_ key: String) -> String? {
            let escaped = NSRegularExpression.escapedPattern(for: key)
            let pattern = #"(?m)^\s*__"# + escaped + #"__\s*=\s*['"]([^'"\r\n]*)['"]"#
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)),
                  let range = Range(match.range(at: 1), in: source) else { return nil }
            return String(source[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        func listValue(_ key: String) -> [String] {
            let escaped = NSRegularExpression.escapedPattern(for: key)
            let assignment = #"(?ms)^\s*__"# + escaped + #"__\s*=\s*(\[[^\]]*\])"#
            if let regex = try? NSRegularExpression(pattern: assignment),
               let match = regex.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)),
               let range = Range(match.range(at: 1), in: source) {
                let body = String(source[range])
                let itemPattern = #"[\"']([^\"']+)[\"']"#
                guard let itemRegex = try? NSRegularExpression(pattern: itemPattern) else { return [] }
                let nsRange = NSRange(body.startIndex..., in: body)
                return itemRegex.matches(in: body, range: nsRange).compactMap {
                    guard let valueRange = Range($0.range(at: 1), in: body) else { return nil }
                    return String(body[valueRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            if let value = stringValue(key), !value.isEmpty { return [value] }
            return []
        }

        guard let id = stringValue("id"), !id.isEmpty else { throw ImportError.missingIdentifier }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard id.unicodeScalars.allSatisfy({ allowed.contains($0) }), id.count <= 80 else {
            throw ImportError.invalidIdentifier
        }
        guard let name = stringValue("name"), !name.isEmpty else { throw ImportError.missingName }

        // Every imported .plugin is executable Python, so consent to execute it
        // is always requested even when the Exteragram file has no permission field.
        var requestedCapabilities: Set<S1lentGramPluginCapability> = [.executePython]
        if let permissions = stringValue("permissions"), !permissions.isEmpty {
            for rawPermission in permissions.split(separator: ",") {
                let permission = rawPermission.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let capability = S1lentGramPluginCapability(rawValue: permission) else {
                    throw ImportError.unsupportedCapability
                }
                requestedCapabilities.insert(capability)
            }
        }

        let minimumVersion = stringValue("min_version")
        let appVersion = stringValue("app_version") ?? minimumVersion.map { ">=" + $0 }
        return Manifest(
            id: id,
            name: name,
            version: stringValue("version") ?? "1.0",
            author: stringValue("author") ?? "Unknown",
            summary: stringValue("description") ?? "",
            appVersion: appVersion,
            sdkVersion: stringValue("sdk_version"),
            icon: stringValue("icon"),
            requirements: listValue("requirements"),
            categories: Array(listValue("category").prefix(3)),
            requestedCapabilities: requestedCapabilities
        )
    }
}
