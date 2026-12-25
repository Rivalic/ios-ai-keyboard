import SwiftUI
import UIKit

struct SetupGuideView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var settingsManager: SettingsManager

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Set up AI Keyboard")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("After installing a properly signed app that includes the keyboard extension, follow these steps on your iPhone.")
                        .foregroundColor(.secondary)

                    SetupStep(number: 1, title: "Open iOS Settings",
                              description: "Go to Settings → General → Keyboard → Keyboards.", icon: "gear")
                    SetupStep(number: 2, title: "Add the keyboard",
                              description: "Tap Add New Keyboard and choose AI Keyboard, if it is listed.", icon: "plus.circle")
                    SetupStep(number: 3, title: "Switch keyboards",
                              description: "Open a normal text field, then tap or hold the globe key to select AI Keyboard.", icon: "globe")
                    SetupStep(number: 4, title: "Use offline without Full Access",
                              description: "Typing, local suggestions and basic local grammar tools do not require network access. Keep Full Access off unless you specifically want the optional connected feature.", icon: "lock.shield")

                    SetupStep(number: 5, title: "Optional: connect Gemini Rewrite",
                              description: "Save your bridge address and keyboard token in this app’s Settings. Enable Allow Full Access in iOS keyboard settings. Tap Copy setup, open the practice field, choose AI Keyboard, then Setup → Paste setup → Connect. Select fictional text and tap Rewrite to preview exactly what will be sent.", icon: "network")

                    Text("Some apps disallow custom keyboards, and iOS uses its own keyboard in secure text fields and certain phone-number fields. An unsigned app or a build that omits the keyboard extension will not be usable here.")
                        .font(.footnote)
                        .foregroundColor(.secondary)

                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label("Open this app's Settings", systemImage: "gear")
                    }
                    .buttonStyle(.bordered)
                    Text("This opens the app-specific Settings page. Navigate to General → Keyboard manually if needed.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct SetupStep: View {
    let number: Int
    let title: String
    let description: String
    let icon: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.headline)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.accentColor.opacity(0.15)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: icon).font(.headline)
                Text(description)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
        .accessibilityElement(children: .combine)
    }
}

struct SetupGuideView_Previews: PreviewProvider {
    static var previews: some View {
        SetupGuideView().environmentObject(SettingsManager.shared)
    }
}
