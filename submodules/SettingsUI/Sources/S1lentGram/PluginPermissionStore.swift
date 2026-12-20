import Foundation

/// Persists per-plugin capability grants separately from imported package metadata.
/// A grant is never inferred from a plugin being installed or enabled.
public actor S1lentGramPluginPermissionStore {
    public enum StoreError: Error {
        case invalidPluginIdentifier
    }

    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(directory: URL? = nil) throws {
        let base: URL
        if let directory {
            base = directory
        } else {
            guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
                throw S1lentGramPluginStore.StoreError.applicationSupportUnavailable
            }
            base = support.appendingPathComponent("S1lentGram/Plugins", isDirectory: true)
        }
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        self.fileURL = base.appendingPathComponent("permissions.json", isDirectory: false)
    }

    public func grantedCapabilities(for pluginID: String) throws -> Set<S1lentGramPluginCapability> {
        try self.validate(pluginID)
        let values = try self.read()
        let rawValues = values[pluginID] ?? []
        return Set(rawValues.compactMap(S1lentGramPluginCapability.init(rawValue:)))
    }

    /// Replaces the complete grant set. Passing an empty set revokes all access.
    public func setGrantedCapabilities(
        _ capabilities: Set<S1lentGramPluginCapability>,
        for pluginID: String
    ) throws {
        try self.validate(pluginID)
        var values = try self.read()
        values[pluginID] = capabilities.map(\.rawValue).sorted()
        try self.write(values)
    }

    public func revokeAll(for pluginID: String) throws {
        try self.setGrantedCapabilities([], for: pluginID)
    }

    public func removeGrants(for pluginID: String) throws {
        try self.validate(pluginID)
        var values = try self.read()
        values.removeValue(forKey: pluginID)
        try self.write(values)
    }

    private func read() throws -> [String: [String]] {
        guard FileManager.default.fileExists(atPath: self.fileURL.path) else {
            return [:]
        }
        return try self.decoder.decode([String: [String]].self, from: Data(contentsOf: self.fileURL))
    }

    private func write(_ values: [String: [String]]) throws {
        let data = try self.encoder.encode(values)
        try data.write(to: self.fileURL, options: .atomic)
    }

    private func validate(_ pluginID: String) throws {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !pluginID.isEmpty,
              pluginID.count <= 80,
              pluginID.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw StoreError.invalidPluginIdentifier
        }
    }
}
