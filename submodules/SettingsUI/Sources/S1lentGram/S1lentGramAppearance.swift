import Foundation

/// Stores S1lentGram accent, message bubble and chat background colors.
/// This model is intentionally UI-independent so it can be shared by settings
/// screens and persisted preferences without coupling it to a specific view.
public struct S1lentGramRGBColor: Codable, Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = Self.clamp(red)
        self.green = Self.clamp(green)
        self.blue = Self.clamp(blue)
    }

    private static func clamp(_ value: Double) -> Double {
        guard value.isFinite else {
            return 0.0
        }
        return min(max(value, 0.0), 1.0)
    }
}

/// Named palettes are starting points; users can still choose a custom accent.
public enum S1lentGramColorPreset: String, Codable, CaseIterable, Sendable {
    case red
    case blue
    case purple
    case green
    case orange
    case custom
}

public struct S1lentGramAppearance: Codable, Equatable, Sendable {
    public var preset: S1lentGramColorPreset
    public var accent: S1lentGramRGBColor
    public var outgoingBubble: S1lentGramRGBColor?
    public var chatBackground: S1lentGramRGBColor?
    public var chatBackgroundSecondary: S1lentGramRGBColor?

    public init(
        preset: S1lentGramColorPreset = .red,
        accent: S1lentGramRGBColor = S1lentGramRGBColor(red: 0.92, green: 0.16, blue: 0.22),
        outgoingBubble: S1lentGramRGBColor? = nil,
        chatBackground: S1lentGramRGBColor? = nil,
        chatBackgroundSecondary: S1lentGramRGBColor? = nil
    ) {
        self.preset = preset
        self.accent = accent
        self.outgoingBubble = outgoingBubble
        self.chatBackground = chatBackground
        self.chatBackgroundSecondary = chatBackgroundSecondary
    }

    public static let defaultValue = S1lentGramAppearance()

    public static func color(for preset: S1lentGramColorPreset) -> S1lentGramRGBColor {
        switch preset {
        case .red:
            return S1lentGramRGBColor(red: 0.92, green: 0.16, blue: 0.22)
        case .blue:
            return S1lentGramRGBColor(red: 0.18, green: 0.48, blue: 0.96)
        case .purple:
            return S1lentGramRGBColor(red: 0.62, green: 0.32, blue: 0.92)
        case .green:
            return S1lentGramRGBColor(red: 0.16, green: 0.68, blue: 0.40)
        case .orange:
            return S1lentGramRGBColor(red: 0.96, green: 0.48, blue: 0.16)
        case .custom:
            return defaultValue.accent
        }
    }
}
