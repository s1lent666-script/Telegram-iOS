import XCTest
@testable import SettingsUI

final class S1lentGramPluginTests: XCTestCase {
    private let validPlugin = """
    __id__ = "sample.plugin"
    __name__ = "Sample Plugin"
    __version__ = "1.2.3"
    __author__ = "S1lentGram"
    __description__ = "A test plugin"
    __app_version__ = "13.5"
    __sdk_version__ = "1"
    """

    func testImporterReadsManifestWithoutExecutingSource() throws {
        let manifest = try S1lentGramPluginImporter.parse(data: Data(self.validPlugin.utf8))
        XCTAssertEqual(manifest.id, "sample.plugin")
        XCTAssertEqual(manifest.name, "Sample Plugin")
        XCTAssertEqual(manifest.version, "1.2.3")
        XCTAssertEqual(manifest.author, "S1lentGram")
        XCTAssertEqual(manifest.summary, "A test plugin")
        XCTAssertEqual(manifest.appVersion, "13.5")
        XCTAssertEqual(manifest.sdkVersion, "1")
    }

    func testImporterRejectsMissingIdentifier() {
        let source = "__name__ = \"No identifier\""
        XCTAssertThrowsError(try S1lentGramPluginImporter.parse(data: Data(source.utf8)))
    }

    func testImporterRejectsInvalidIdentifier() {
        let source = "__id__ = \"bad/id\"\n__name__ = \"Invalid\""
        XCTAssertThrowsError(try S1lentGramPluginImporter.parse(data: Data(source.utf8))) { error in
            guard case S1lentGramPluginImporter.ImportError.invalidIdentifier = error else {
                return XCTFail("Expected invalid identifier error")
            }
        }
    }

    func testImporterRejectsOversizedFile() {
        let data = Data(repeating: 65, count: S1lentGramPluginImporter.maximumFileSize + 1)
        XCTAssertThrowsError(try S1lentGramPluginImporter.parse(data: data)) { error in
            guard case S1lentGramPluginImporter.ImportError.fileTooLarge = error else {
                return XCTFail("Expected file too large error")
            }
        }
    }

    func testStoreInstallToggleAndRemove() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try S1lentGramPluginStore(directory: directory)
        let installed = try await store.install(
            data: Data(self.validPlugin.utf8),
            originalFileName: "sample.plugin"
        )
        XCTAssertFalse(installed.isEnabled)

        try await store.setEnabled(true, id: installed.manifest.id)
        let enabled = try await store.installedPlugins()
        XCTAssertEqual(enabled.count, 1)
        XCTAssertTrue(enabled[0].isEnabled)

        try await store.remove(id: installed.manifest.id)
        let remaining = try await store.installedPlugins()
        XCTAssertTrue(remaining.isEmpty)
    }

    func testStoreRejectsDuplicateIdentifier() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try S1lentGramPluginStore(directory: directory)
        _ = try await store.install(data: Data(self.validPlugin.utf8), originalFileName: "one.plugin")
        do {
            _ = try await store.install(data: Data(self.validPlugin.utf8), originalFileName: "two.plugin")
            XCTFail("Expected duplicate identifier rejection")
        } catch S1lentGramPluginStore.StoreError.duplicateIdentifier {
            // Expected.
        }
    }
    func testStoreRejectsPathTraversalIdentifiers() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try S1lentGramPluginStore(directory: directory)
        do {
            try await store.setEnabled(true, id: "../outside")
            XCTFail("Expected invalid identifier rejection")
        } catch S1lentGramPluginStore.StoreError.invalidIdentifier {
            // Expected.
        }
        do {
            try await store.remove(id: "../outside")
            XCTFail("Expected invalid identifier rejection")
        } catch S1lentGramPluginStore.StoreError.invalidIdentifier {
            // Expected.
        }
    }


    func testPluginContextGrantsOnlyExplicitCapabilities() {
        let context = S1lentGramPluginContext(grantedCapabilities: [.customizeAppearance])
        XCTAssertTrue(context.has(.customizeAppearance))
        XCTAssertFalse(context.has(.readProfile))
        XCTAssertNoThrow(try context.require(.customizeAppearance))
        XCTAssertThrowsError(try context.require(.readProfile)) { error in
            guard case S1lentGramPluginContext.PermissionError.notGranted(.readProfile) = error else {
                return XCTFail("Expected missing read-profile permission")
            }
        }
    }

    func testPluginCapabilityIdentifiersAreStable() {
        XCTAssertEqual(S1lentGramPluginCapability.customizeAppearance.rawValue, "appearance.customize")
        XCTAssertEqual(S1lentGramPluginCapability.useDeviceMotion.rawValue, "device.motion")
    }

}
