import Foundation
import Combine

/// A suite name alone does not prove access to a shared container.
/// The base/personal build deliberately runs without an App Group.
enum SettingsStorage {
    static let fallbackGroup = "group.com.rivalic.aikeyboard.shared"

    static var groupDefaults: UserDefaults? {
        let configured = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String
        let group = configured.flatMap { $0.hasPrefix("group.") ? $0 : nil } ?? fallbackGroup
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else {
            return nil
        }
        return UserDefaults(suiteName: group)
    }

    static var defaults: UserDefaults { groupDefaults ?? .standard }

    static func bool(_ defaults: UserDefaults, _ key: String, fallback: Bool) -> Bool {
        defaults.object(forKey: key) as? Bool ?? fallback
    }

}

final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()
    private let defaults: UserDefaults
    let sharedSettingsAvailable: Bool

    @Published var enablePredictions: Bool {
        didSet { defaults.set(enablePredictions, forKey: "enablePredictions") }
    }
    @Published var enableAutocomplete: Bool {
        didSet { defaults.set(enableAutocomplete, forKey: "enableAutocomplete") }
    }
    @Published var enableGrammarCheck: Bool {
        didSet { defaults.set(enableGrammarCheck, forKey: "enableGrammarCheck") }
    }
    @Published var enableTextGeneration: Bool {
        didSet { defaults.set(enableTextGeneration, forKey: "enableTextGeneration") }
    }
    @Published var autoCapitalization: Bool {
        didSet { defaults.set(autoCapitalization, forKey: "autoCapitalization") }
    }
    @Published var autoCorrection: Bool {
        didSet { defaults.set(autoCorrection, forKey: "autoCorrection") }
    }
    @Published var keyClickSound: Bool {
        didSet { defaults.set(keyClickSound, forKey: "keyClickSound") }
    }
    @Published var hapticFeedback: Bool {
        didSet { defaults.set(hapticFeedback, forKey: "hapticFeedback") }
    }

    private init() {
        let group = SettingsStorage.groupDefaults
        let storage = group ?? .standard
        defaults = storage
        sharedSettingsAvailable = group != nil
        enablePredictions = SettingsStorage.bool(storage, "enablePredictions", fallback: true)
        enableAutocomplete = SettingsStorage.bool(storage, "enableAutocomplete", fallback: true)
        enableGrammarCheck = SettingsStorage.bool(storage, "enableGrammarCheck", fallback: true)
        enableTextGeneration = SettingsStorage.bool(storage, "enableTextGeneration", fallback: true)
        autoCapitalization = SettingsStorage.bool(storage, "autoCapitalization", fallback: true)
        autoCorrection = SettingsStorage.bool(storage, "autoCorrection", fallback: false)
        keyClickSound = SettingsStorage.bool(storage, "keyClickSound", fallback: false)
        hapticFeedback = SettingsStorage.bool(storage, "hapticFeedback", fallback: true)

    }
}
