import Foundation

/// Persistent registry for imported packages. It never executes plugin code.
public actor S1lentGramPluginStore {
    public struct InstalledPlugin: Codable, Equatable, Sendable {
        public let manifest: S1lentGramPluginImporter.Manifest
        public var isEnabled: Bool
        public let fileName: String
    }

    public enum StoreError: Error { case duplicateIdentifier, pluginNotFound, invalidIdentifier, applicationSupportUnavailable, sourceUnavailable, sourceTooLarge }

    private let directory: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(directory: URL? = nil) throws {
        if let directory {
            self.directory = directory
        } else {
            guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
                throw StoreError.applicationSupportUnavailable
            }
            self.directory = base.appendingPathComponent("S1lentGram/Plugins", isDirectory: true)
        }
        try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    public func installedPlugins() throws -> [InstalledPlugin] {
        let urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "sgplugin" }
        return try urls.map { try decoder.decode(InstalledPlugin.self, from: Data(contentsOf: $0)) }
            .sorted { $0.manifest.name.localizedCaseInsensitiveCompare($1.manifest.name) == .orderedAscending }
    }

    @discardableResult
    public func install(data: Data, originalFileName: String) throws -> InstalledPlugin {
        let manifest = try S1lentGramPluginImporter.parse(data: data)
        guard !(try installedPlugins()).contains(where: { $0.manifest.id == manifest.id }) else {
            throw StoreError.duplicateIdentifier
        }
        let record = InstalledPlugin(manifest: manifest, isEnabled: false, fileName: originalFileName)
        let sourceURL = directory.appendingPathComponent(manifest.id + ".plugin")
        let recordURL = directory.appendingPathComponent(manifest.id + ".sgplugin")
        try data.write(to: sourceURL, options: .atomic)
        do {
            try encoder.encode(record).write(to: recordURL, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: sourceURL)
            throw error
        }
        return record
    }

    /// Returns the original imported source only for an installed plugin ID.
    /// Source is read as UTF-8 and bounded again before it reaches the interpreter.
    public func source(for id: String) throws -> String {
        try validateIdentifier(id)
        guard (try installedPlugins()).contains(where: { $0.manifest.id == id }) else {
            throw StoreError.pluginNotFound
        }
        let sourceURL = directory.appendingPathComponent(id + ".plugin")
        guard FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw StoreError.sourceUnavailable
        }
        let data = try Data(contentsOf: sourceURL)
        guard data.count <= S1lentGramPluginImporter.maximumFileSize else {
            throw StoreError.sourceTooLarge
        }
        guard let source = String(data: data, encoding: .utf8), !source.contains("\\u{0}") else {
            throw StoreError.sourceUnavailable
        }
        return source
    }

    private func validateIdentifier(_ id: String) throws {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !id.isEmpty, id.count <= 80, id.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw StoreError.invalidIdentifier
        }
    }

    public func setEnabled(_ enabled: Bool, id: String) throws {
        try validateIdentifier(id)
        let records = try installedPlugins()
        guard let old = records.first(where: { $0.manifest.id == id }) else {
            throw StoreError.pluginNotFound
        }
        let updated = InstalledPlugin(manifest: old.manifest, isEnabled: enabled, fileName: old.fileName)
        try encoder.encode(updated).write(
            to: directory.appendingPathComponent(id + ".sgplugin"), options: .atomic
        )
    }

    public func remove(id: String) throws {
        try validateIdentifier(id)
        guard (try installedPlugins()).contains(where: { $0.manifest.id == id }) else {
            throw StoreError.pluginNotFound
        }
        let manager = FileManager.default
        let recordURL = directory.appendingPathComponent(id + ".sgplugin")
        let sourceURL = directory.appendingPathComponent(id + ".plugin")
        if manager.fileExists(atPath: sourceURL.path) {
            try manager.removeItem(at: sourceURL)
        }
        if manager.fileExists(atPath: recordURL.path) {
            try manager.removeItem(at: recordURL)
        }
    }
}
