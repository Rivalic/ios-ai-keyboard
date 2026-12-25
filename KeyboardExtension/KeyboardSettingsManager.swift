import Foundation

final class KeyboardSettingsManager {
    static let shared = KeyboardSettingsManager()
    private static let fallbackGroup = "group.com.rivalic.aikeyboard.shared"


    // Check the actual container rather than assuming suiteName guarantees access.
    // The keyboard remains functional with its own sandbox when it has no group.
    private var groupDefaults: UserDefaults? {
        let configured = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String
        let group = configured.flatMap { $0.hasPrefix("group.") ? $0 : nil } ?? Self.fallbackGroup
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else {
            return nil
        }
        return UserDefaults(suiteName: group)
    }

    private var defaults: UserDefaults { groupDefaults ?? .standard }

    private func bool(_ key: String, fallback: Bool) -> Bool {
        defaults.object(forKey: key) as? Bool ?? fallback
    }

    var sharedSettingsAvailable: Bool { groupDefaults != nil }

    var enablePredictions: Bool { bool("enablePredictions", fallback: true) }
    var enableAutocomplete: Bool { bool("enableAutocomplete", fallback: true) }
    var enableGrammarCheck: Bool { bool("enableGrammarCheck", fallback: true) }
    var enableTextGeneration: Bool { bool("enableTextGeneration", fallback: true) }
    var autoCapitalization: Bool { bool("autoCapitalization", fallback: true) }
    var autoCorrection: Bool { bool("autoCorrection", fallback: false) }
    var keyClickSound: Bool { bool("keyClickSound", fallback: false) }
    var hapticFeedback: Bool { bool("hapticFeedback", fallback: true) }
    var isDarkMode: Bool { bool("isDarkMode", fallback: true) }
    var selectedAccent: String { defaults.string(forKey: "selectedAccent") ?? "Blue" }

    private init() {}
}
