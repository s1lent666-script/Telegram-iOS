import Foundation

/// Persists S1lentGram's appearance selection independently of Telegram's
/// account-specific settings. The stored value is local to this app install.
@MainActor
public final class S1lentGramAppearanceStore {
    private let defaults: UserDefaults
    private let storageKey = "S1lentGram.Appearance.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> S1lentGramAppearance {
        guard
            let data = self.defaults.data(forKey: self.storageKey),
            let appearance = try? JSONDecoder().decode(S1lentGramAppearance.self, from: data)
        else {
            return .defaultValue
        }
        return appearance
    }

    public func save(_ appearance: S1lentGramAppearance) throws {
        let data = try JSONEncoder().encode(appearance)
        self.defaults.set(data, forKey: self.storageKey)
    }

    public func reset() {
        self.defaults.removeObject(forKey: self.storageKey)
    }
}
