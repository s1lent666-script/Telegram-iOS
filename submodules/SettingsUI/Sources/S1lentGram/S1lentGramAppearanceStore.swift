import Foundation

/// Persists S1lentGram's appearance selection independently of Telegram's
/// account-specific settings. The stored value is local to this app install.
@MainActor
public final class S1lentGramAppearanceStore {
    private let defaults: UserDefaults
    private let storageKey = "S1lentGram.Appearance.v1"
    private let savedThemesKey = "S1lentGram.Appearance.SavedThemes.v1"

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

    public func savedThemeNames() -> [String] {
        return self.readSavedThemes().keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    public func savedTheme(named name: String) -> S1lentGramAppearance? {
        return self.readSavedThemes()[name]
    }

    public func saveTheme(_ appearance: S1lentGramAppearance, named name: String) throws {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedName.isEmpty else {
            throw NSError(domain: "S1lentGramAppearanceStore", code: 1, userInfo: [NSLocalizedDescriptionKey: "Укажи название темы."])
        }
        var themes = self.readSavedThemes()
        themes[normalizedName] = appearance
        self.defaults.set(try JSONEncoder().encode(themes), forKey: self.savedThemesKey)
    }

    public func removeTheme(named name: String) {
        var themes = self.readSavedThemes()
        themes.removeValue(forKey: name)
        if let data = try? JSONEncoder().encode(themes) {
            self.defaults.set(data, forKey: self.savedThemesKey)
        }
    }

    public func reset() {
        self.defaults.removeObject(forKey: self.storageKey)
    }

    private func readSavedThemes() -> [String: S1lentGramAppearance] {
        guard
            let data = self.defaults.data(forKey: self.savedThemesKey),
            let themes = try? JSONDecoder().decode([String: S1lentGramAppearance].self, from: data)
        else {
            return [:]
        }
        return themes
    }
}
