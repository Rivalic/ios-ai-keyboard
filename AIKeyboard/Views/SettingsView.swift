import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @EnvironmentObject var themeManager: ThemeManager
    var body: some View {
        NavigationView {
            Form {
                Section {
                    Toggle("Dark Mode", isOn: $themeManager.isDarkMode)
                    Picker("Accent Color", selection: $themeManager.selectedAccent) {
                        ForEach(ThemeManager.AccentOption.allCases, id: \.self) { option in
                            HStack {
                                Circle().fill(option.color).frame(width: 20, height: 20)
                                Text(option.rawValue)
                            }.tag(option)
                        }
                    }
                } header: {
                    Text("Appearance")
                } footer: {
                    Text(settingsManager.sharedSettingsAvailable
                         ? "Appearance is saved in the shared App Group. The keyboard can read it when the container is accessible."
                         : "These preferences affect this app. The standalone keyboard uses its own defaults.")
                }

                Section {
                    Toggle("Smart Predictions", isOn: $settingsManager.enablePredictions)
                    Toggle("Autocomplete", isOn: $settingsManager.enableAutocomplete)
                    Toggle("Local grammar tools", isOn: $settingsManager.enableGrammarCheck)
                    Toggle("Advanced writing tools", isOn: $settingsManager.enableTextGeneration)
                    Toggle("Auto-Capitalization", isOn: $settingsManager.autoCapitalization)
                    Toggle("Key Click Sound", isOn: $settingsManager.keyClickSound)
                    Toggle("Haptic Feedback", isOn: $settingsManager.hapticFeedback)
                } header: {
                    Text("Typing and writing")
                } footer: {
                    Text(settingsManager.sharedSettingsAvailable
                         ? "Suggestions and basic grammar checks work locally. Advanced online tools still require a configured proxy and permission. Sounds also depend on iOS keyboard sound settings."
                         : "Offline typing works with the keyboard's own defaults. Typing preferences do not sync in this build. Gemini setup transfers separately. Sounds depend on iOS keyboard sound settings.")
                }

                GeminiSetupSection()

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Local first", systemImage: "lock.shield.fill")
                            .font(.headline)
                        Text("The keyboard does not send text to a server while you type. The local writing tools use limited rules and predictions, not a bundled language model.")
                            .foregroundColor(.secondary)
                        Text("If you enable cloud writing, each online writing action requires Full Access and your confirmation. Only the displayed excerpt and requested operation are sent to the saved endpoint. Review the result before applying it.")
                            .foregroundColor(.secondary)
                        Text("Your proxy and any AI provider it uses may process the excerpt under their own policies. Use an endpoint you trust, avoid sending sensitive text, and tap Setup → Disconnect on the keyboard to revoke access there.")
                            .foregroundColor(.secondary)
                    }
                    .font(.subheadline)
                    .padding(.vertical, 4)
                } header: {
                    Text("Privacy")
                }

                Section {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                            .foregroundColor(.secondary)
                    }
                    Link("GitHub Repository", destination: URL(string: "https://github.com/Rivalic/crimson-keyboard-ios")!)
                } header: {
                    Text("About")
                }
            }
            .navigationTitle("Settings")

        }
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
            .environmentObject(SettingsManager.shared)
            .environmentObject(ThemeManager.shared)
    }
}
