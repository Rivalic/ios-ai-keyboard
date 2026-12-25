import SwiftUI

struct FeaturesView: View {
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Write with fewer distractions")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("A native keyboard extension with offline typing and optional, explicitly requested online writing assistance.")
                        .foregroundColor(.secondary)
                    FeatureCard(icon: "text.cursor", title: "Local suggestions",
                                description: "Word and phrase suggestions use local rules and dictionaries. Completions and next-word suggestions are separate.",
                                color: .blue)
                    FeatureCard(icon: "checkmark.seal", title: "Review before applying",
                                description: "Basic grammar improvements can be previewed before replacing text. Writing assistance is not a silent autocorrect.",
                                color: .green)
                    FeatureCard(icon: "sparkles", title: "Optional advanced AI",
                                description: "Rewrite, Tone and Translate can use Google Gemini through your trusted HTTPS bridge. Improve stays offline. No AI subscription, API key or model is bundled.",
                                color: .purple)
                    FeatureCard(icon: "lock.shield", title: "You choose what leaves your device",
                                description: "Online requests are off by default. They require a paired bridge token, explicit permission, iOS Full Access and your confirmation for the displayed excerpt.",
                                color: .orange)
                    FeatureCard(icon: "globe", title: "iOS keyboard support",
                                description: "Use the globe key to switch keyboards. Some apps and secure or phone-number fields require Apple's system keyboard.",
                                color: .gray)
                }
                .padding()
            }
            .navigationTitle("Features")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct FeaturesView_Previews: PreviewProvider {
    static var previews: some View { FeaturesView() }
}
