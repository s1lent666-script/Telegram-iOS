import XCTest
@testable import SettingsUI

final class S1lentGramPluginTests: XCTestCase {
    @MainActor
    func testAppearanceStoreSavesLoadsAndDeletesNamedThemes() throws {
        let suiteName = "S1lentGramAppearanceTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = S1lentGramAppearanceStore(defaults: defaults)
        let appearance = S1lentGramAppearance(
            preset: .custom,
            accent: S1lentGramRGBColor(red: 0.3, green: 0.2, blue: 0.8),
            outgoingBubble: S1lentGramRGBColor(red: 0.8, green: 0.2, blue: 0.3),
            chatBackground: S1lentGramRGBColor(red: 0.02, green: 0.03, blue: 0.04)
        )
        try store.saveTheme(appearance, named: "Midnight")
        XCTAssertEqual(store.savedThemeNames(), ["Midnight"])
        XCTAssertEqual(store.savedTheme(named: "Midnight"), appearance)
        store.removeTheme(named: "Midnight")
        XCTAssertTrue(store.savedThemeNames().isEmpty)
    }

    func testAppearanceRGBValuesAreClamped() {
        let color = S1lentGramRGBColor(red: 1.5, green: -0.2, blue: .nan)
        XCTAssertEqual(color.red, 1.0)
        XCTAssertEqual(color.green, 0.0)
        XCTAssertEqual(color.blue, 0.0)
    }

    func testAppearancePersistsIndependentOutgoingBubbleColor() throws {
        let appearance = S1lentGramAppearance(
            preset: .custom,
            accent: S1lentGramRGBColor(red: 0.9, green: 0.1, blue: 0.2),
            outgoingBubble: S1lentGramRGBColor(red: 0.1, green: 0.3, blue: 0.8)
        )
        let data = try JSONEncoder().encode(appearance)
        let decoded = try JSONDecoder().decode(S1lentGramAppearance.self, from: data)
        XCTAssertEqual(decoded, appearance)
    }

    func testAppearancePersistsCustomChatBackground() throws {
        let appearance = S1lentGramAppearance(
            preset: .custom,
            accent: S1lentGramRGBColor(red: 0.9, green: 0.2, blue: 0.1),
            outgoingBubble: S1lentGramRGBColor(red: 0.1, green: 0.4, blue: 0.8),
            chatBackground: S1lentGramRGBColor(red: 0.02, green: 0.03, blue: 0.06),
            chatBackgroundSecondary: S1lentGramRGBColor(red: 0.08, green: 0.02, blue: 0.12)
        )
        let data = try JSONEncoder().encode(appearance)
        let decoded = try JSONDecoder().decode(S1lentGramAppearance.self, from: data)
        XCTAssertEqual(decoded.chatBackground, appearance.chatBackground)
        XCTAssertEqual(decoded.chatBackgroundSecondary, appearance.chatBackgroundSecondary)
        XCTAssertEqual(decoded.outgoingBubble, appearance.outgoingBubble)
    }

    func testAppearanceDecodesSettingsSavedBeforeBubbleColorWasAdded() throws {
        let legacy = """
        {
          "preset": "red",
          "accent": { "red": 0.92, "green": 0.16, "blue": 0.22 }
        }
        """
        let decoded = try JSONDecoder().decode(S1lentGramAppearance.self, from: Data(legacy.utf8))
        XCTAssertNil(decoded.outgoingBubble)
        XCTAssertNil(decoded.chatBackground)
        XCTAssertNil(decoded.chatBackgroundSecondary)
        XCTAssertEqual(decoded.accent, S1lentGramAppearance.defaultValue.accent)
    }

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

    func testImporterParsesDeclaredCapabilities() throws {
        let source = self.validPlugin + "\n__permissions__ = \"python.execute, chat.events.observe\""
        let manifest = try S1lentGramPluginImporter.parse(data: Data(source.utf8))
        XCTAssertEqual(manifest.requestedCapabilities, [.executePython, .observeChatEvents])
    }

    func testImporterReadsExteragramMetadataAndRequiresPythonConsent() throws {
        let source = """
        __id__ = "hello_world"
        __name__ = "Hello World"
        __description__ = "Exteragram sample"
        __author__ = "@tester"
        __version__ = "1.0.0"
        __icon__ = "exteraPlugins/1"
        __app_version__ = ">=12.5.1"
        __sdk_version__ = ">=1.4.4.3"
        __requirements__ = ["mpmath", "tinydb"]
        __category__ = ["chats", "tools"]
        """
        let manifest = try S1lentGramPluginImporter.parse(data: Data(source.utf8))
        XCTAssertEqual(manifest.id, "hello_world")
        XCTAssertEqual(manifest.icon, "exteraPlugins/1")
        XCTAssertEqual(manifest.appVersion, ">=12.5.1")
        XCTAssertEqual(manifest.sdkVersion, ">=1.4.4.3")
        XCTAssertEqual(manifest.requirements, ["mpmath", "tinydb"])
        XCTAssertEqual(manifest.categories, ["chats", "tools"])
        XCTAssertEqual(manifest.requestedCapabilities, [.executePython])
    }

    func testImporterSupportsLegacyMinimumVersionMetadata() throws {
        let source = "__id__ = \"legacy_plugin\"\n__name__ = \"Legacy\"\n__min_version__ = \"12.0\""
        let manifest = try S1lentGramPluginImporter.parse(data: Data(source.utf8))
        XCTAssertEqual(manifest.appVersion, ">=12.0")
        XCTAssertEqual(manifest.requestedCapabilities, [.executePython])
    }

    func testImporterRejectsUnknownCapability() {
        let source = self.validPlugin + "\n__permissions__ = \"python.execute, filesystem.root\""
        XCTAssertThrowsError(try S1lentGramPluginImporter.parse(data: Data(source.utf8))) { error in
            guard case S1lentGramPluginImporter.ImportError.unsupportedCapability = error else {
                return XCTFail("Expected unsupported capability error")
            }
        }
    }

    func testManifestDecodesOlderRecordsWithoutCapabilityField() throws {
        let legacy = """
        {
          "id": "sample.plugin",
          "name": "Sample Plugin",
          "version": "1.0.0",
          "author": "S1lentGram",
          "summary": "Legacy record",
          "appVersion": null,
          "sdkVersion": null
        }
        """
        let manifest = try JSONDecoder().decode(
            S1lentGramPluginImporter.Manifest.self,
            from: Data(legacy.utf8)
        )
        XCTAssertTrue(manifest.requestedCapabilities.isEmpty)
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
        let restoredSource = try await store.source(for: installed.manifest.id)
        XCTAssertEqual(restoredSource, self.validPlugin)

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



    func testPermissionStorePersistsAndRevokesCapabilityGrants() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try S1lentGramPluginPermissionStore(directory: directory)
        try await store.setGrantedCapabilities([.readProfile, .observeChatEvents], for: "sample.plugin")

        let reopenedStore = try S1lentGramPluginPermissionStore(directory: directory)
        let restored = try await reopenedStore.grantedCapabilities(for: "sample.plugin")
        XCTAssertEqual(restored, [.readProfile, .observeChatEvents])

        try await reopenedStore.revokeAll(for: "sample.plugin")
        let revoked = try await store.grantedCapabilities(for: "sample.plugin")
        XCTAssertTrue(revoked.isEmpty)
    }

    func testPermissionStoreRejectsUnsafePluginIdentifiers() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try S1lentGramPluginPermissionStore(directory: directory)
        do {
            try await store.setGrantedCapabilities([.readProfile], for: "../outside")
            XCTFail("Expected invalid plugin identifier rejection")
        } catch S1lentGramPluginPermissionStore.StoreError.invalidPluginIdentifier {
            // Expected.
        }
    }

    private actor RuntimeTestPlugin: S1lentGramNativePlugin {
        let descriptor = S1lentGramPluginDescriptor(
            identifier: "sample.plugin",
            displayName: "Sample Plugin",
            version: "1.2.3",
            requestedCapabilities: [.observeChatEvents]
        )
        private(set) var didStart = false
        private(set) var didStop = false
        private(set) var receivedEvents: [S1lentGramPluginEvent] = []

        func start(context: S1lentGramPluginContext) async throws {
            try context.require(.observeChatEvents)
            self.didStart = true
        }

        func stop() async {
            self.didStop = true
        }

        func handle(event: S1lentGramPluginEvent, context: S1lentGramPluginContext) async {
            self.receivedEvents.append(event)
        }

        func state() -> (Bool, Bool, [S1lentGramPluginEvent]) {
            return (self.didStart, self.didStop, self.receivedEvents)
        }
    }

    func testRuntimeStartsEnabledNativePluginAndRoutesEvents() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try S1lentGramPluginStore(directory: directory)
        let installed = try await store.install(
            data: Data(self.validPlugin.utf8),
            originalFileName: "sample.plugin"
        )
        try await store.setEnabled(true, id: installed.manifest.id)

        let plugin = RuntimeTestPlugin()
        let runtime = S1lentGramPluginRuntime()
        try await runtime.register(plugin)
        let report = try await runtime.activateEnabledPlugins(
            from: store,
            grantsByPluginID: ["sample.plugin": [.observeChatEvents]]
        )

        XCTAssertEqual(report.started, ["sample.plugin"])
        XCTAssertTrue(report.missingImplementations.isEmpty)
        await runtime.dispatch(.chatOpened(peerId: 42))
        let state = await plugin.state()
        XCTAssertTrue(state.0)
        XCTAssertEqual(state.2, [.chatOpened(peerId: 42)])

        try await store.setEnabled(false, id: "sample.plugin")
        _ = try await runtime.activateEnabledPlugins(from: store, grantsByPluginID: [:])
        let stoppedState = await plugin.state()
        XCTAssertTrue(stoppedState.1)
        let activeIDs = await runtime.activeIdentifiers()
        XCTAssertTrue(activeIDs.isEmpty)
    }

    func testRuntimeDoesNotStartPluginWithoutRequestedPermission() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try S1lentGramPluginStore(directory: directory)
        let installed = try await store.install(
            data: Data(self.validPlugin.utf8),
            originalFileName: "sample.plugin"
        )
        try await store.setEnabled(true, id: installed.manifest.id)

        let runtime = S1lentGramPluginRuntime()
        try await runtime.register(RuntimeTestPlugin())
        let report = try await runtime.activateEnabledPlugins(from: store, grantsByPluginID: [:])

        XCTAssertEqual(report.missingPermissions, ["sample.plugin"])
        let activeIDs = await runtime.activeIdentifiers()
        XCTAssertTrue(activeIDs.isEmpty)
    }

    func testRuntimeLoadsPersistedPermissionsBeforeActivation() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try S1lentGramPluginStore(directory: directory)
        let permissionStore = try S1lentGramPluginPermissionStore(directory: directory)
        let installed = try await store.install(
            data: Data(self.validPlugin.utf8),
            originalFileName: "sample.plugin"
        )
        try await store.setEnabled(true, id: installed.manifest.id)

        let plugin = RuntimeTestPlugin()
        let runtime = S1lentGramPluginRuntime()
        try await runtime.register(plugin)

        let denied = try await runtime.activateEnabledPlugins(
            from: store,
            permissionStore: permissionStore
        )
        XCTAssertEqual(denied.missingPermissions, ["sample.plugin"])

        try await permissionStore.setGrantedCapabilities([.observeChatEvents], for: "sample.plugin")
        let allowed = try await runtime.activateEnabledPlugins(
            from: store,
            permissionStore: permissionStore
        )
        XCTAssertEqual(allowed.started, ["sample.plugin"])
        let state = await plugin.state()
        XCTAssertTrue(state.0)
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

    func testAppearanceRGBValuesAreClampedToValidRange() {
        let color = S1lentGramRGBColor(red: -0.5, green: 0.4, blue: 1.5)
        XCTAssertEqual(color.red, 0.0)
        XCTAssertEqual(color.green, 0.4, accuracy: 0.0001)
        XCTAssertEqual(color.blue, 1.0)
    }

    func testAppearancePresetsProvideDistinctAccentColors() {
        let red = S1lentGramAppearance.color(for: .red)
        let blue = S1lentGramAppearance.color(for: .blue)
        let purple = S1lentGramAppearance.color(for: .purple)
        XCTAssertNotEqual(red, blue)
        XCTAssertNotEqual(blue, purple)
        XCTAssertEqual(S1lentGramAppearance.defaultValue.preset, .red)
    }

    func testAppearanceCanBeEncodedAndDecoded() throws {
        let appearance = S1lentGramAppearance(
            preset: .custom,
            accent: S1lentGramRGBColor(red: 0.12, green: 0.34, blue: 0.56)
        )
        let data = try JSONEncoder().encode(appearance)
        let decoded = try JSONDecoder().decode(S1lentGramAppearance.self, from: data)
        XCTAssertEqual(decoded, appearance)
    }

    func testSecretRoomEyeFrameUsesArtworkRelativePosition() {
        let frame = S1lentGramSecretRoomLayout.eyeFrame(
            in: CGSize(width: 393, height: 852),
            artworkSize: CGSize(width: 851, height: 1847)
        )
        XCTAssertEqual(frame.midX, 196.5, accuracy: 0.1)
        XCTAssertEqual(frame.width, 212.22, accuracy: 0.1)
        XCTAssertEqual(frame.height, 169.78, accuracy: 0.1)
        XCTAssertEqual(frame.midY, 698.64, accuracy: 1.0)
    }

    func testSecretRoomEyeFrameCentersAspectFitArtworkOnWideContainer() {
        let frame = S1lentGramSecretRoomLayout.eyeFrame(
            in: CGSize(width: 852, height: 393),
            artworkSize: CGSize(width: 851, height: 1847)
        )
        XCTAssertEqual(frame.midX, 426, accuracy: 0.1)
        XCTAssertLessThan(frame.minY, 393)
        XCTAssertGreaterThan(frame.maxY, 0)
    }

    func testSecretRoomEyeFrameRejectsInvalidSizes() {
        XCTAssertEqual(
            S1lentGramSecretRoomLayout.eyeFrame(
                in: .zero,
                artworkSize: CGSize(width: 851, height: 1847)
            ),
            .zero
        )
    }


    func testPythonRuntimeRejectsDisabledInstalledPlugin() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try S1lentGramPluginStore(directory: directory)
        let permissionStore = try S1lentGramPluginPermissionStore(directory: directory)
        let source = self.validPlugin + "\n__permissions__ = \"python.execute\""
        let installed = try await store.install(
            data: Data(source.utf8),
            originalFileName: "sample.plugin"
        )
        try await permissionStore.setGrantedCapabilities([.executePython], for: installed.manifest.id)

        let runtime = S1lentGramPythonRuntime()
        do {
            try await runtime.executeInstalledPlugin(
                pluginID: installed.manifest.id,
                from: store,
                permissionStore: permissionStore
            )
            XCTFail("Expected disabled plugin to be rejected")
        } catch S1lentGramPythonRuntime.RuntimeError.pluginNotEnabled {
            // Expected: granting permission does not automatically enable a plugin.
        }
    }

    func testPythonRuntimeRequiresAllDeclaredGrants() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = try S1lentGramPluginStore(directory: directory)
        let permissionStore = try S1lentGramPluginPermissionStore(directory: directory)
        let source = self.validPlugin + "\n__permissions__ = \"python.execute, profile.read\""
        let installed = try await store.install(
            data: Data(source.utf8),
            originalFileName: "sample.plugin"
        )
        try await store.setEnabled(true, id: installed.manifest.id)
        try await permissionStore.setGrantedCapabilities([.executePython], for: installed.manifest.id)

        let runtime = S1lentGramPythonRuntime()
        do {
            try await runtime.executeInstalledPlugin(
                pluginID: installed.manifest.id,
                from: store,
                permissionStore: permissionStore
            )
            XCTFail("Expected missing declared grant to be rejected")
        } catch S1lentGramPythonRuntime.RuntimeError.permissionDenied {
            // Expected: every capability declared in the manifest must be granted.
        }
    }

    func testPythonRuntimeRequiresExplicitExecutionPermission() async throws {
        let runtime = S1lentGramPythonRuntime()
        do {
            try await runtime.execute(
                source: "print('not allowed')",
                pluginID: "sample.plugin",
                context: S1lentGramPluginContext(grantedCapabilities: [])
            )
            XCTFail("Expected Python execution to be denied")
        } catch S1lentGramPythonRuntime.RuntimeError.permissionDenied {
            // Expected: installation or enablement alone is not consent.
        }
    }

    func testPythonRuntimeRejectsOversizedSource() async throws {
        let runtime = S1lentGramPythonRuntime()
        let source = String(repeating: "x", count: S1lentGramPythonRuntime.maximumSourceSize + 1)
        let context = S1lentGramPluginContext(grantedCapabilities: [.executePython])
        do {
            try await runtime.execute(
                source: source,
                pluginID: "sample.plugin",
                context: context
            )
            XCTFail("Expected oversized Python source to be rejected")
        } catch S1lentGramPythonRuntime.RuntimeError.sourceTooLarge {
            // Expected: plugin source size is bounded before interpretation.
        }
    }

    func testPythonRuntimeRejectsUnsafePluginIdentifier() async throws {
        let runtime = S1lentGramPythonRuntime()
        let context = S1lentGramPluginContext(grantedCapabilities: [.executePython])
        do {
            try await runtime.execute(
                source: "print('unsafe id')",
                pluginID: "../outside",
                context: context
            )
            XCTFail("Expected invalid plugin identifier to be rejected")
        } catch S1lentGramPythonRuntime.RuntimeError.invalidPluginIdentifier {
            // Expected: plugin identifiers cannot escape their storage scope.
        }
    }

}
