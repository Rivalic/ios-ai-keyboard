import SwiftUI

struct HomeView: View {
    @EnvironmentObject var themeManager: ThemeManager
    @EnvironmentObject var settingsManager: SettingsManager
    @State private var showSetupGuide = false
    @State private var practiceText = ""

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 14) {
                        Image(systemName: "keyboard.fill")
                            .font(.system(size: 52))
                            .foregroundColor(themeManager.accentColor)
                            .padding(24)
                            .background(Circle().fill(themeManager.accentColor.opacity(0.12)))
                            .accessibilityHidden(true)
                        Text("AI Keyboard")
                            .font(.largeTitle.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("A local-first writing companion")
                            .font(.headline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 12)

                    SetupCard(showSetupGuide: $showSetupGuide)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Try the keyboard")
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("After adding the extension in iOS Settings, use the globe key to select AI Keyboard and type here.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        TextEditor(text: $practiceText)
                            .frame(minHeight: 130)
                            .padding(6)
                            .background(Color(.systemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.25)))
                            .accessibilityLabel("Practice text")
                        Button("Clear practice text") { practiceText = "" }
                            .disabled(practiceText.isEmpty)
                    }
                    .padding(18)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Writing tools")
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        FeatureCard(icon: "text.cursor", title: "Suggestions and completion",
                                    description: "Lightweight local word and phrase suggestions.", color: .blue)
                        FeatureCard(icon: "checkmark.seal", title: "Local grammar",
                                    description: "Basic spacing and capitalization improvements, with a preview.", color: .green)
                        FeatureCard(icon: "sparkles", title: "Optional cloud tools",
                                    description: "Rewrite, tone or translation with your own configured writing proxy and explicit consent.", color: .purple)
                        FeatureCard(icon: "lock.shield", title: "Privacy-first",
                                    description: "Offline typing does not require a network or Full Access.", color: .orange)
                    }

                    if !settingsManager.sharedSettingsAvailable {
                        Label("Standalone build: keyboard defaults are independent from this app's settings.", systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showSetupGuide) { SetupGuideView() }
        }
    }
}

struct SetupCard: View {
    @Binding var showSetupGuide: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Keyboard setup", systemImage: "keyboard")
                .font(.headline)
            Text("Add the keyboard extension in iOS Settings. The app cannot determine from this screen whether the keyboard is already enabled.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("View setup guide") { showSetupGuide = true }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))
    }
}

struct FeatureCard: View {
    let icon: String
    let title: String
    let description: String
    let color: Color

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(description)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
        .accessibilityElement(children: .combine)
    }
}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        HomeView()
            .environmentObject(ThemeManager.shared)
            .environmentObject(SettingsManager.shared)
    }
}
