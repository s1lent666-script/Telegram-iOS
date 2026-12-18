import Foundation

/// Capabilities are explicit permissions requested by a native S1lentGram plugin.
public enum S1lentGramPluginCapability: String, CaseIterable, Codable, Hashable, Sendable {
    case readProfile = "profile.read"
    case customizeAppearance = "appearance.customize"
    case observeChatEvents = "chat.events.observe"
    case addSettings = "settings.add"
    case useDeviceMotion = "device.motion"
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
        self.grantedCapabilities.contains(capability)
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

/// Native plugins are compiled into the signed iOS application.
/// Imported Python/DEX .plugin files remain inert and cannot conform at runtime.
public protocol S1lentGramNativePlugin: Sendable {
    var descriptor: S1lentGramPluginDescriptor { get }
    func start(context: S1lentGramPluginContext) async throws
    func stop() async
}
