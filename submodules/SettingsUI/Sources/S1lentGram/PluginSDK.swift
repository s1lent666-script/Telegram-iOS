import Foundation
import Darwin
#if canImport(Python)
import Python
#endif

/// Capabilities are explicit permissions requested by an installed S1lentGram plugin.
public enum S1lentGramPluginCapability: String, CaseIterable, Codable, Hashable, Sendable {
    case readProfile = "profile.read"
    case customizeAppearance = "appearance.customize"
    case observeChatEvents = "chat.events.observe"
    case addSettings = "settings.add"
    case useDeviceMotion = "device.motion"
    case executePython = "python.execute"
    case clipboardWrite = "clipboard.write"
    case openExternalURL = "url.open"
    case deviceHaptics = "device.haptics"
    case deviceInfoRead = "device.info"
    case systemDialog = "system.dialog"
    case notificationsPost = "notifications.post"
    case sharePresent = "share.present"
}

/// Stable metadata for a plugin implementation compiled into the application.
public struct S1lentGramPluginDescriptor: Equatable, Sendable {
    public let identifier: String
    public let displayName: String
    public let version: String
    public let requestedCapabilities: Set<S1lentGramPluginCapability>

    public init(
        identifier: String,
        displayName: String,
        version: String,
        requestedCapabilities: Set<S1lentGramPluginCapability> = []
    ) {
        self.identifier = identifier
        self.displayName = displayName
        self.version = version
        self.requestedCapabilities = requestedCapabilities
    }
}

/// The host passes only the permissions the user has granted to this plugin.
public struct S1lentGramPluginContext: Sendable {
    public let grantedCapabilities: Set<S1lentGramPluginCapability>

    public init(grantedCapabilities: Set<S1lentGramPluginCapability>) {
        self.grantedCapabilities = grantedCapabilities
    }

    public func has(_ capability: S1lentGramPluginCapability) -> Bool {
        return self.grantedCapabilities.contains(capability)
    }

    public func require(_ capability: S1lentGramPluginCapability) throws {
        guard self.has(capability) else {
            throw PermissionError.notGranted(capability)
        }
    }

    public enum PermissionError: Error, Equatable {
        case notGranted(S1lentGramPluginCapability)
    }
}

/// Events exposed by the host. Payloads intentionally contain only the data
/// required by the corresponding capability.
public enum S1lentGramPluginEvent: Sendable, Equatable {
    case applicationDidBecomeActive
    case chatOpened(peerId: Int64)
    case messageReceived(peerId: Int64, messageId: Int64)
}

/// Native plugin implementations are compiled into the signed application.
/// Imported Python source is handled separately by S1lentGramPythonRuntime,
/// and only after explicit user approval of the plugin's requested capabilities.
public protocol S1lentGramNativePlugin: Sendable {
    var descriptor: S1lentGramPluginDescriptor { get }
    func start(context: S1lentGramPluginContext) async throws
    func stop() async
    func handle(event: S1lentGramPluginEvent, context: S1lentGramPluginContext) async
}

public extension S1lentGramNativePlugin {
    func handle(event: S1lentGramPluginEvent, context: S1lentGramPluginContext) async {
        // Event handling is opt-in for each native plugin.
    }
}

/// Lifecycle and event router for native modules linked into S1lentGram.
public actor S1lentGramPluginRuntime {
    public struct ActivationReport: Equatable, Sendable {
        public let started: [String]
        public let missingImplementations: [String]
        public let missingPermissions: [String]
        public let failedToStart: [String]
    }

    public enum RuntimeError: Error, Equatable {
        case duplicateImplementation(String)
        case invalidImplementationIdentifier(String)
    }

    private var implementations: [String: any S1lentGramNativePlugin] = [:]
    private var activePluginIDs: Set<String> = []
    private var activeContexts: [String: S1lentGramPluginContext] = [:]

    public init() {}

    /// Register a reviewed native implementation that is compiled into the app.
    public func register(_ plugin: any S1lentGramNativePlugin) throws {
        let descriptor = plugin.descriptor
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !descriptor.identifier.isEmpty,
              descriptor.identifier.count <= 80,
              descriptor.identifier.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw RuntimeError.invalidImplementationIdentifier(descriptor.identifier)
        }
        guard self.implementations[descriptor.identifier] == nil else {
            throw RuntimeError.duplicateImplementation(descriptor.identifier)
        }
        self.implementations[descriptor.identifier] = plugin
    }

    /// Starts enabled imported plugins only when a matching native module is
    /// registered. Grants are supplied by the host's user-consent layer.
    public func activateEnabledPlugins(
        from store: S1lentGramPluginStore,
        grantsByPluginID: [String: Set<S1lentGramPluginCapability>]
    ) async throws -> ActivationReport {
        let installed = try await store.installedPlugins()
        let enabledIDs = Set(installed.filter { $0.isEnabled }.map { $0.manifest.id })
        let disabledActiveIDs = self.activePluginIDs.filter { !enabledIDs.contains($0) }
        for activeID in disabledActiveIDs {
            await self.stop(id: activeID)
        }
        var started: [String] = []
        var missing: [String] = []
        var denied: [String] = []
        var failed: [String] = []

        for record in installed where record.isEnabled {
            let id = record.manifest.id
            guard let implementation = self.implementations[id] else {
                missing.append(id)
                continue
            }
            if self.activePluginIDs.contains(id) {
                continue
            }

            let descriptor = implementation.descriptor
            let granted = grantsByPluginID[id] ?? []
            let effectiveGrants = granted.intersection(descriptor.requestedCapabilities)
            guard descriptor.requestedCapabilities.isSubset(of: effectiveGrants) else {
                denied.append(id)
                continue
            }

            do {
                try await implementation.start(
                    context: S1lentGramPluginContext(grantedCapabilities: effectiveGrants)
                )
                self.activePluginIDs.insert(id)
                self.activeContexts[id] = S1lentGramPluginContext(grantedCapabilities: effectiveGrants)
                started.append(id)
            } catch {
                failed.append(id)
            }
        }

        return ActivationReport(
            started: started.sorted(),
            missingImplementations: missing.sorted(),
            missingPermissions: denied.sorted(),
            failedToStart: failed.sorted()
        )
    }

    /// Loads persisted user grants and activates enabled plugins in one host call.
    public func activateEnabledPlugins(
        from store: S1lentGramPluginStore,
        permissionStore: S1lentGramPluginPermissionStore
    ) async throws -> ActivationReport {
        let installed = try await store.installedPlugins()
        var grantsByPluginID: [String: Set<S1lentGramPluginCapability>] = [:]
        for record in installed where record.isEnabled {
            grantsByPluginID[record.manifest.id] = try await permissionStore.grantedCapabilities(
                for: record.manifest.id
            )
        }
        return try await self.activateEnabledPlugins(
            from: store,
            grantsByPluginID: grantsByPluginID
        )
    }

    public func stop(id: String) async {
        guard self.activePluginIDs.remove(id) != nil,
              let implementation = self.implementations[id] else {
            return
        }
        self.activeContexts.removeValue(forKey: id)
        await implementation.stop()
    }

    public func stopAll() async {
        let ids = self.activePluginIDs.sorted()
        for id in ids {
            await self.stop(id: id)
        }
    }

    /// Dispatches events only to active modules that explicitly requested
    /// and received the chat-event capability.
    public func dispatch(_ event: S1lentGramPluginEvent) async {
        for id in self.activePluginIDs.sorted() {
            guard let implementation = self.implementations[id],
                  implementation.descriptor.requestedCapabilities.contains(.observeChatEvents) else {
                continue
            }
            guard let context = self.activeContexts[id], context.has(.observeChatEvents) else {
                continue
            }
            await implementation.handle(event: event, context: context)
        }
    }

    public func activeIdentifiers() -> [String] {
        return self.activePluginIDs.sorted()
    }
}


/// Executes trusted Python plugin source through the embedded CPython 3.11 C API.
///
/// CPython runs inside the application process and is NOT a security sandbox.
/// The host must only call this API after the user has enabled the plugin and
/// explicitly granted the `python.execute` capability. Never pass secrets or
/// privileged host objects into the Python environment.
public actor S1lentGramPythonRuntime {
    public static let shared = S1lentGramPythonRuntime()
    public static let maximumSourceSize = 512 * 1024
    private var loadedPluginIDs: Set<String> = []

    public enum RuntimeError: Error, Equatable {
        case invalidPluginIdentifier
        case sourceTooLarge
        case permissionDenied
        case pluginNotEnabled
        case interpreterNotEmbedded
        case pythonResourcesBundleNotFound
        case pythonHomeNotFound
        case applicationPathNotFound
        case incompatiblePythonVersion(String)
        case initializationFailed
        case executionFailed(Int32)
        case dependencyInstallationFailed(String)
    }

    public init() {}

    public struct OutgoingMessageResult: Equatable, Sendable {
        public let message: String
        public let cancelled: Bool

        public init(message: String, cancelled: Bool) {
            self.message = message
            self.cancelled = cancelled
        }
    }

    /// Synchronous, GIL-protected bridge for the chat send path. It exposes only
    /// the text and account slot to Python; Telegram objects never cross the boundary.
    public static func dispatchOutgoingMessage(account: Int32, message: String) -> OutgoingMessageResult {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else {
            return OutgoingMessageResult(message: message, cancelled: false)
        }
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }

        let encodedMessage = Data(message.utf8).base64EncodedString()
        let script = """
        import base64 as _s1lentgram_base64
        import json as _s1lentgram_json
        import types as _s1lentgram_types
        import s1lentgram_runtime as _s1lentgram_runtime
        _s1lentgram_params = _s1lentgram_types.SimpleNamespace(
            message=_s1lentgram_base64.b64decode('\(encodedMessage)').decode('utf-8')
        )
        _s1lentgram_hook_result = _s1lentgram_runtime.dispatch_send_message(
            \(account), _s1lentgram_params
        )
        _s1lentgram_final_params = (
            _s1lentgram_hook_result.params
            if _s1lentgram_hook_result.params is not None
            else _s1lentgram_params
        )
        _s1lentgram_dispatch_output = _s1lentgram_json.dumps({
            "message": getattr(_s1lentgram_final_params, "message", None),
            "cancelled": _s1lentgram_hook_result.strategy.value == "cancel",
        }, ensure_ascii=False)
        """
        let status = script.withCString { pointer in
            PyRun_SimpleStringFlags(pointer, nil)
        }
        guard status == 0,
              let mainModule = "__main__".withCString({ PyImport_AddModule($0) }),
              let globals = PyModule_GetDict(mainModule),
              let outputObject = "_s1lentgram_dispatch_output".withCString({ PyDict_GetItemString(globals, $0) }),
              let outputPointer = PyUnicode_AsUTF8(outputObject),
              let outputData = String(cString: outputPointer).data(using: .utf8),
              let output = (try? JSONSerialization.jsonObject(with: outputData)) as? [String: Any] else {
            return OutgoingMessageResult(message: message, cancelled: false)
        }
        let updatedMessage = output["message"] as? String ?? message
        let cancelled = output["cancelled"] as? Bool ?? false
        return OutgoingMessageResult(message: updatedMessage, cancelled: cancelled)
        #else
        return OutgoingMessageResult(message: message, cancelled: false)
        #endif
    }

    /// Runs Python request hooks against the opaque serialized Telegram request payload.
    public static func dispatchPreRequest(account: Int64, name: String, payload: Data) -> (payload: Data?, cancelled: Bool) {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else { return (nil, false) }
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let encodedName = Data(name.utf8).base64EncodedString()
        let encodedPayload = payload.base64EncodedString()
        let script = """
        import base64 as _b64
        import json as _json
        import types as _types
        import s1lentgram_runtime as _runtime
        _request_name = _b64.b64decode('\(encodedName)').decode('utf-8')
        _request = _types.SimpleNamespace(name=_request_name, payload='\(encodedPayload)')
        _request_result = _runtime.dispatch_pre_request(_request_name, \(account), _request)
        _request_value = _request_result.request if _request_result.request is not None else _request
        _request_payload = _request_value if isinstance(_request_value, bytes) else getattr(_request_value, 'payload', None)
        if isinstance(_request_payload, bytes):
            _request_payload = _b64.b64encode(_request_payload).decode('ascii')
        _request_output = _json.dumps({
            'payload': _request_payload if isinstance(_request_payload, str) else None,
            'cancelled': _request_result.strategy.value == 'cancel',
        })
        """
        let status = script.withCString { PyRun_SimpleStringFlags($0, nil) }
        guard status == 0,
              let module = "__main__".withCString({ PyImport_AddModule($0) }),
              let globals = PyModule_GetDict(module),
              let value = "_request_output".withCString({ PyDict_GetItemString(globals, $0) }),
              let pointer = PyUnicode_AsUTF8(value),
              let data = String(cString: pointer).data(using: .utf8),
              let output = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return (nil, false)
        }
        let modified = (output["payload"] as? String).flatMap { Data(base64Encoded: $0) }
        return (modified, output["cancelled"] as? Bool ?? false)
        #else
        return (nil, false)
        #endif
    }

    /// Runs post-request hooks; a plugin may replace the opaque response bytes before TL parsing.
    public static func dispatchPostRequest(account: Int64, name: String, payload: Data?, error: String?) -> Data? {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else { return nil }
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let encodedName = Data(name.utf8).base64EncodedString()
        let encodedPayload = payload?.base64EncodedString() ?? ""
        let encodedError = Data((error ?? "").utf8).base64EncodedString()
        let hasPayload = payload != nil ? "True" : "False"
        let script = """
        import base64 as _b64
        import json as _json
        import types as _types
        import s1lentgram_runtime as _runtime
        _post_name = _b64.b64decode('\(encodedName)').decode('utf-8')
        _post_response = _types.SimpleNamespace(name=_post_name, payload='\(encodedPayload)') if \(hasPayload) else None
        _post_error = _b64.b64decode('\(encodedError)').decode('utf-8') or None
        _post_result = _runtime.dispatch_post_request(_post_name, \(account), _post_response, _post_error)
        _post_value = _post_result.response if _post_result.response is not None else _post_response
        _post_payload = _post_value if isinstance(_post_value, bytes) else getattr(_post_value, 'payload', None)
        if isinstance(_post_payload, bytes):
            _post_payload = _b64.b64encode(_post_payload).decode('ascii')
        _post_output = _json.dumps(_post_payload if isinstance(_post_payload, str) else None)
        """
        let status = script.withCString { PyRun_SimpleStringFlags($0, nil) }
        guard status == 0,
              let module = "__main__".withCString({ PyImport_AddModule($0) }),
              let globals = PyModule_GetDict(module),
              let value = "_post_output".withCString({ PyDict_GetItemString(globals, $0) }),
              let pointer = PyUnicode_AsUTF8(value),
              let data = String(cString: pointer).data(using: .utf8),
              let encoded = (try? JSONSerialization.jsonObject(with: data)) as? String else {
            return nil
        }
        return Data(base64Encoded: encoded)
        #else
        return nil
        #endif
    }

    /// Observes a typed Telegram update without changing Telegram's pts/qts/seq state machine.
    public static func dispatchUpdate(account: Int64, name: String, payload: String) {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else { return }
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let encodedName = Data(name.utf8).base64EncodedString()
        let encodedPayload = Data(payload.utf8).base64EncodedString()
        let script = """
        import base64 as _b64
        import types as _types
        import s1lentgram_runtime as _runtime
        _update_name = _b64.b64decode('\(encodedName)').decode('utf-8')
        _update_payload = _b64.b64decode('\(encodedPayload)').decode('utf-8')
        _runtime.dispatch_update(
            _update_name, \(account),
            _types.SimpleNamespace(name=_update_name, payload=_update_payload)
        )
        """
        _ = script.withCString { PyRun_SimpleStringFlags($0, nil) }
        #endif
    }

    /// Observes a Telegram updates container (for example an UpdateGroup).
    public static func dispatchUpdatesContainer(account: Int64, name: String, payload: String) {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else { return }
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let encodedName = Data(name.utf8).base64EncodedString()
        let encodedPayload = Data(payload.utf8).base64EncodedString()
        let script = """
        import base64 as _b64
        import types as _types
        import s1lentgram_runtime as _runtime
        _updates_name = _b64.b64decode('\(encodedName)').decode('utf-8')
        _updates_payload = _b64.b64decode('\(encodedPayload)').decode('utf-8')
        _runtime.dispatch_updates(
            _updates_name, \(account),
            _types.SimpleNamespace(name=_updates_name, payload=_updates_payload)
        )
        """
        _ = script.withCString { PyRun_SimpleStringFlags($0, nil) }
        #endif
    }

    /// Broadcasts app foreground/background lifecycle events to loaded Python plugins.
    public static func dispatchAppEvent(_ event: String) {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else { return }
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let encodedEvent = Data(event.utf8).base64EncodedString()
        let script = """
        import base64 as _s1lentgram_base64
        import s1lentgram_runtime as _s1lentgram_runtime
        _s1lentgram_event = _s1lentgram_base64.b64decode('\(encodedEvent)').decode('utf-8')
        _s1lentgram_runtime.dispatch_app_event(_s1lentgram_event)
        """
        _ = script.withCString { PyRun_SimpleStringFlags($0, nil) }
        #endif
    }

    /// Returns native-renderable settings descriptors from a loaded Python plugin.
    public static func settingsDescriptors(pluginID: String) -> [[String: Any]] {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else { return [] }
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let encodedID = Data(pluginID.utf8).base64EncodedString()
        let script = """
        import base64 as _s1lentgram_base64
        import json as _s1lentgram_json
        import s1lentgram_runtime as _s1lentgram_runtime
        _s1lentgram_settings_id = _s1lentgram_base64.b64decode('\(encodedID)').decode('utf-8')
        _s1lentgram_settings_json = _s1lentgram_json.dumps(
            _s1lentgram_runtime.describe_plugin_settings(_s1lentgram_settings_id),
            ensure_ascii=False,
        )
        """
        let status = script.withCString { PyRun_SimpleStringFlags($0, nil) }
        guard status == 0,
              let mainModule = "__main__".withCString({ PyImport_AddModule($0) }),
              let globals = PyModule_GetDict(mainModule),
              let outputObject = "_s1lentgram_settings_json".withCString({ PyDict_GetItemString(globals, $0) }),
              let outputPointer = PyUnicode_AsUTF8(outputObject),
              let data = String(cString: outputPointer).data(using: .utf8),
              let descriptors = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return descriptors
        #else
        return []
        #endif
    }

    /// Returns menu items registered by a loaded Python plugin.
    public static func menuDescriptors(pluginID: String) -> [[String: Any]] {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else { return [] }
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let encodedID = Data(pluginID.utf8).base64EncodedString()
        let script = """
        import base64 as _s1lentgram_base64
        import json as _s1lentgram_json
        import s1lentgram_runtime as _s1lentgram_runtime
        _s1lentgram_menu_id = _s1lentgram_base64.b64decode('\(encodedID)').decode('utf-8')
        _s1lentgram_menu_json = _s1lentgram_json.dumps(
            _s1lentgram_runtime.describe_plugin_menu_items(_s1lentgram_menu_id),
            ensure_ascii=False,
        )
        """
        let status = script.withCString { PyRun_SimpleStringFlags($0, nil) }
        guard status == 0,
              let mainModule = "__main__".withCString({ PyImport_AddModule($0) }),
              let globals = PyModule_GetDict(mainModule),
              let outputObject = "_s1lentgram_menu_json".withCString({ PyDict_GetItemString(globals, $0) }),
              let outputPointer = PyUnicode_AsUTF8(outputObject),
              let data = String(cString: outputPointer).data(using: .utf8),
              let descriptors = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return descriptors
        #else
        return []
        #endif
    }

    /// Lists commands from every loaded plugin for a native Telegram menu surface.
    public static func registeredMenuDescriptors(menuType: String) -> [[String: Any]] {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else { return [] }
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let encodedType = Data(menuType.utf8).base64EncodedString()
        let script = """
        import base64 as _b64
        import json as _json
        import s1lentgram_runtime as _runtime
        _native_menu_type = _b64.b64decode('\(encodedType)').decode('utf-8')
        _native_menu_json = _json.dumps(
            _runtime.describe_registered_menu_items(_native_menu_type),
            ensure_ascii=False,
        )
        """
        let status = script.withCString { PyRun_SimpleStringFlags($0, nil) }
        guard status == 0,
              let module = "__main__".withCString({ PyImport_AddModule($0) }),
              let globals = PyModule_GetDict(module),
              let value = "_native_menu_json".withCString({ PyDict_GetItemString(globals, $0) }),
              let pointer = PyUnicode_AsUTF8(value),
              let data = String(cString: pointer).data(using: .utf8),
              let descriptors = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return descriptors
        #else
        return []
        #endif
    }

    /// Invokes one Python menu action and returns an optional text result.
    public static func invokePluginMenuItem(pluginID: String, itemID: String, context: [String: Any] = [:]) throws -> String? {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else {
            throw RuntimeError.interpreterNotEmbedded
        }
        let encodedID = Data(pluginID.utf8).base64EncodedString()
        let encodedItemID = Data(itemID.utf8).base64EncodedString()
        let contextData = try JSONSerialization.data(withJSONObject: context, options: [.sortedKeys])
        let encodedContext = contextData.base64EncodedString()
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let script = """
        import base64 as _s1lentgram_base64
        import json as _s1lentgram_json
        import types as _s1lentgram_types
        import s1lentgram_runtime as _s1lentgram_runtime
        _s1lentgram_menu_plugin_id = _s1lentgram_base64.b64decode('\(encodedID)').decode('utf-8')
        _s1lentgram_menu_item_id = _s1lentgram_base64.b64decode('\(encodedItemID)').decode('utf-8')
        _s1lentgram_menu_context_dict = _s1lentgram_json.loads(_s1lentgram_base64.b64decode('\(encodedContext)').decode('utf-8'))
        _s1lentgram_menu_context = _s1lentgram_types.SimpleNamespace(**_s1lentgram_menu_context_dict)
        _s1lentgram_menu_result = _s1lentgram_runtime.dispatch_menu_item(
            _s1lentgram_menu_plugin_id, _s1lentgram_menu_item_id,
            context=_s1lentgram_menu_context
        )
        _s1lentgram_menu_result_json = _s1lentgram_json.dumps(
            _s1lentgram_menu_result,
            ensure_ascii=False,
            default=str,
        )
        """
        let status = script.withCString { PyRun_SimpleStringFlags($0, nil) }
        guard status == 0,
              let mainModule = "__main__".withCString({ PyImport_AddModule($0) }),
              let globals = PyModule_GetDict(mainModule),
              let outputObject = "_s1lentgram_menu_result_json".withCString({ PyDict_GetItemString(globals, $0) }),
              let outputPointer = PyUnicode_AsUTF8(outputObject),
              let data = String(cString: outputPointer).data(using: .utf8) else {
            throw RuntimeError.executionFailed(status)
        }
        return String(data: data, encoding: .utf8)
        #else
        throw RuntimeError.interpreterNotEmbedded
        #endif
    }

    /// Persists one declared plugin setting and invokes its optional on_change callback.
    public static func updatePluginSetting(pluginID: String, key: String, value: Any) throws {
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else {
            throw RuntimeError.interpreterNotEmbedded
        }
        let valueData = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys])
        let encodedID = Data(pluginID.utf8).base64EncodedString()
        let encodedKey = Data(key.utf8).base64EncodedString()
        let encodedValue = valueData.base64EncodedString()
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let script = """
        import base64 as _s1lentgram_base64
        import json as _s1lentgram_json
        import s1lentgram_runtime as _s1lentgram_runtime
        _s1lentgram_setting_id = _s1lentgram_base64.b64decode('\(encodedID)').decode('utf-8')
        _s1lentgram_setting_key = _s1lentgram_base64.b64decode('\(encodedKey)').decode('utf-8')
        _s1lentgram_setting_value = _s1lentgram_json.loads(
            _s1lentgram_base64.b64decode('\(encodedValue)').decode('utf-8')
        )
        _s1lentgram_runtime.update_plugin_setting(
            _s1lentgram_setting_id, _s1lentgram_setting_key, _s1lentgram_setting_value
        )
        """
        let status = script.withCString { PyRun_SimpleStringFlags($0, nil) }
        guard status == 0 else {
            throw RuntimeError.executionFailed(status)
        }
        #else
        throw RuntimeError.interpreterNotEmbedded
        #endif
    }

    /// True only when the CPython framework is linked into this build.
    public static var isAvailable: Bool {
        #if canImport(Python)
        return true
        #else
        return false
        #endif
    }

    /// Loads and executes an installed plugin only when it is enabled and
    /// every declared capability (including Python execution) has been granted.
    public func executeInstalledPlugin(
        pluginID: String,
        from store: S1lentGramPluginStore,
        permissionStore: S1lentGramPluginPermissionStore
    ) async throws {
        guard !self.loadedPluginIDs.contains(pluginID) else {
            return
        }
        let records = try await store.installedPlugins()
        guard let record = records.first(where: { $0.manifest.id == pluginID }),
              record.isEnabled else {
            throw RuntimeError.pluginNotEnabled
        }
        guard record.manifest.requestedCapabilities.contains(.executePython) else {
            throw RuntimeError.permissionDenied
        }

        let granted = try await permissionStore.grantedCapabilities(for: pluginID)
        guard record.manifest.requestedCapabilities.isSubset(of: granted),
              granted.contains(.executePython) else {
            throw RuntimeError.permissionDenied
        }

        let source = try await store.source(for: pluginID)
        let context = S1lentGramPluginContext(grantedCapabilities: granted)
        try self.execute(source: source, pluginID: pluginID, context: context)
        self.loadedPluginIDs.insert(pluginID)
    }

    /// Loads every enabled Python plugin with all declared permissions already granted.
    /// Plugins without explicit grants remain disabled at runtime and are not executed.
    /// Returns identifiers that failed to start; one failure does not block other plugins.
    public func activateEnabledPlugins(
        from store: S1lentGramPluginStore,
        permissionStore: S1lentGramPluginPermissionStore
    ) async throws -> [String] {
        let records = try await store.installedPlugins()
        var failed: [String] = []
        for record in records where record.isEnabled && record.manifest.requestedCapabilities.contains(.executePython) {
            do {
                try await self.executeInstalledPlugin(
                    pluginID: record.manifest.id,
                    from: store,
                    permissionStore: permissionStore
                )
            } catch {
                failed.append(record.manifest.id)
            }
        }
        return failed.sorted()
    }

    /// Calls the Exteragram-compatible unload lifecycle for an enabled Python plugin.
    public func unloadPlugin(id: String) throws {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !id.isEmpty, id.count <= 80,
              id.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw RuntimeError.invalidPluginIdentifier
        }
        #if canImport(Python)
        guard Py_IsInitialized() != 0 else { return }
        let gilState = PyGILState_Ensure()
        defer { PyGILState_Release(gilState) }
        let script = """
        import s1lentgram_runtime as _s1lentgram_runtime
        import s1lentgram_dependencies as _s1lentgram_dependencies
        _s1lentgram_runtime.dispatch_app_event("stop", '\(id)')
        _s1lentgram_runtime.unload_plugin('\(id)')
        _s1lentgram_dependencies.release_plugin_requirements('\(id)')
        """
        let status = script.withCString { pointer in
            PyRun_SimpleStringFlags(pointer, nil)
        }
        guard status == 0 else {
            throw RuntimeError.executionFailed(status)
        }
        #endif
        self.loadedPluginIDs.remove(id)
    }

    /// Execute a plugin source string after validating its identity, size and
    /// explicit runtime permission. Each call is serialized by this actor.
    public func execute(
        source: String,
        pluginID: String,
        context: S1lentGramPluginContext
    ) throws {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !pluginID.isEmpty,
              pluginID.count <= 80,
              pluginID.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw RuntimeError.invalidPluginIdentifier
        }
        guard source.utf8.count <= Self.maximumSourceSize else {
            throw RuntimeError.sourceTooLarge
        }
        guard context.has(.executePython) else {
            throw RuntimeError.permissionDenied
        }

        #if canImport(Python)
        try self.initializeInterpreter()
        let gilState = PyGILState_Ensure()
        defer {
            PyGILState_Release(gilState)
        }

        let sourceBase64 = Data(source.utf8).base64EncodedString()
        let permissionLiteral = "[" + context.grantedCapabilities
            .map { "'\($0.rawValue)'" }
            .sorted()
            .joined(separator: ", ") + "]"
        let bootstrap = """
        import base64 as _s1lentgram_base64
        import s1lentgram_runtime as _s1lentgram_runtime
        import s1lentgram_dependencies as _s1lentgram_dependencies
        _s1lentgram_dependency_error_text = ""
        _s1lentgram_plugin_id = '\(pluginID)'
        _s1lentgram_permissions = \(permissionLiteral)
        _s1lentgram_source = _s1lentgram_base64.b64decode('\(sourceBase64)').decode('utf-8')
        try:
            _s1lentgram_dependencies.install_plugin_requirements(
                _s1lentgram_plugin_id, _s1lentgram_source
            )
        except Exception as _s1lentgram_dependency_error:
            _s1lentgram_dependency_error_text = str(_s1lentgram_dependency_error)
            raise
        try:
            _s1lentgram_runtime.load_plugin(
                _s1lentgram_plugin_id,
                _s1lentgram_source,
                _s1lentgram_permissions,
            )
            _s1lentgram_runtime.dispatch_app_event("start", _s1lentgram_plugin_id)
        except Exception:
            _s1lentgram_dependencies.release_plugin_requirements(_s1lentgram_plugin_id)
            raise
        """
        let status = bootstrap.withCString { sourcePointer in
            PyRun_SimpleStringFlags(sourcePointer, nil)
        }
        guard status == 0 else {
            if let mainModule = "__main__".withCString({ PyImport_AddModule($0) }),
               let globals = PyModule_GetDict(mainModule),
               let errorObject = "_s1lentgram_dependency_error_text".withCString({ PyDict_GetItemString(globals, $0) }),
               let errorPointer = PyUnicode_AsUTF8(errorObject) {
                let details = String(cString: errorPointer)
                if !details.isEmpty {
                    throw RuntimeError.dependencyInstallationFailed(details)
                }
            }
            throw RuntimeError.executionFailed(status)
        }
        #else
        throw RuntimeError.interpreterNotEmbedded
        #endif
    }

    #if canImport(Python)
    private func initializeInterpreter() throws {
        // BeeWare's app bundle includes a resource bundle containing the
        // selected iOS slice's bin/include/lib tree and the host Python package.
        guard let resourcesURL = Bundle.main.url(
            forResource: "PythonRuntimeResources",
            withExtension: "bundle"
        ), let resourcesBundle = Bundle(url: resourcesURL),
           let resourcesRoot = resourcesBundle.resourceURL else {
            throw RuntimeError.pythonResourcesBundleNotFound
        }

        let pythonHomeURL = resourcesRoot.appendingPathComponent("PythonHome", isDirectory: true)
        let standardLibraryURL = pythonHomeURL
            .appendingPathComponent("lib", isDirectory: true)
            .appendingPathComponent("python3.11", isDirectory: true)
        let extensionModulesURL = standardLibraryURL.appendingPathComponent("lib-dynload", isDirectory: true)
        let pythonLibraryURL = pythonHomeURL
            .appendingPathComponent("lib", isDirectory: true)
            .appendingPathComponent("libpython3.11.dylib", isDirectory: false)

        guard FileManager.default.fileExists(atPath: pythonHomeURL.appendingPathComponent("bin").path),
              FileManager.default.fileExists(atPath: pythonHomeURL.appendingPathComponent("include").path),
              FileManager.default.fileExists(atPath: standardLibraryURL.path),
              FileManager.default.fileExists(atPath: extensionModulesURL.path),
              FileManager.default.fileExists(atPath: pythonLibraryURL.path) else {
            throw RuntimeError.pythonHomeNotFound
        }

        let applicationPathURL = pythonHomeURL.appendingPathComponent("app", isDirectory: true)
        guard FileManager.default.fileExists(atPath: applicationPathURL.path) else {
            throw RuntimeError.applicationPathNotFound
        }

        // CPython reads the shared standard library relative to PYTHONHOME;
        // PYTHONPATH adds the host SDK and the architecture-specific extension modules.
        guard let applicationSupportURL = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            throw RuntimeError.applicationPathNotFound
        }
        let pluginDataURL = applicationSupportURL
            .appendingPathComponent("S1lentGram", isDirectory: true)
            .appendingPathComponent("PluginData", isDirectory: true)
        try FileManager.default.createDirectory(
            at: pluginDataURL,
            withIntermediateDirectories: true
        )
        setenv("S1LENTGRAM_PLUGIN_DATA_ROOT", pluginDataURL.path, 1)

        setenv("PYTHONHOME", pythonHomeURL.path, 1)
        let pythonPath = [
            applicationPathURL.path,
            extensionModulesURL.path,
        ].joined(separator: ":")
        setenv("PYTHONPATH", pythonPath, 1)

        if Py_IsInitialized() == 0 {
            Py_Initialize()
            guard Py_IsInitialized() != 0 else {
                throw RuntimeError.initializationFailed
            }
            // Release the initialization thread's GIL. Each execution call
            // acquires/releases it with PyGILState_Ensure/Release.
            _ = PyEval_SaveThread()
        }

        let version = String(cString: Py_GetVersion())
        guard version.hasPrefix("3.11.") else {
            throw RuntimeError.incompatiblePythonVersion(version)
        }
    }
    #endif
}
