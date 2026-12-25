import SwiftUI
import UIKit

struct GeminiSetupSection: View {
    @State private var address = ""
    @State private var token = ""
    @State private var mode: BridgeMode = .demo
    @State private var saved: BridgeConfiguration?
    @State private var pending: BridgeConfiguration?
    @State private var confirm = false
    @State private var status = ""

    var body: some View {
        Section {
            TextField("https://your-bridge.example/api/write", text: $address)
                .keyboardType(.URL).textInputAutocapitalization(.never).disableAutocorrection(true)
                .accessibilityLabel("Your bridge HTTPS endpoint")
            SecureField("43-character keyboard access token", text: $token)
                .textInputAutocapitalization(.never).disableAutocorrection(true)
            Picker("Gemini API project", selection: $mode) {
                ForEach(BridgeMode.allCases, id: \.rawValue) { m in Text(m.label).tag(m) }
            }
            Text("Use your own bridge token, never a Google API key. Choose Paid only if this API project has active Cloud Billing. Gemini Plus alone does not establish that.")
                .font(.footnote)
            Button("Review and save setup") {
                guard let c = BridgeConfiguration(address: address.trimmingCharacters(in: .whitespacesAndNewlines),
                        token: token.trimmingCharacters(in: .whitespacesAndNewlines), mode: mode) else {
                    status = "Enter the complete HTTPS /api/write address and a 43-character keyboard token."; return
                }
                pending = c; confirm = true
            }
            if let c = saved {
                Text("Saved: \(c.endpoint.absoluteString)\n\(c.mode.label)").font(.footnote)
                Button("Copy setup for keyboard (60 seconds)") {
                    let transfer = BridgeTransfer(c)
                    guard let data = try? JSONEncoder().encode(transfer) else { return }
                    UIPasteboard.general.setItems([[BridgeTransfer.pasteType: data]],
                        options: [.localOnly: true, .expirationDate: transfer.expires])
                    status = "In the practice field, select AI Keyboard → Setup → Paste setup → Connect. Your typing was not copied."
                }
                .disabled(!token.isEmpty || address != c.endpoint.absoluteString || mode != c.mode)
                Button("Forget setup in companion app", role: .destructive) {
                    do {
                        try BridgeVault.remove(); saved = nil; address = ""; token = ""; mode = .demo
                        status = "Companion copy removed. In the keyboard, tap Setup → Disconnect. Revoke the token on the bridge for immediate server-side revocation."
                    } catch { status = "Couldn’t remove the local configuration." }
                }
            }
            if !status.isEmpty { Text(status).font(.footnote) }
        } header: { Text("Connect Gemini Rewrite") }
          footer: { Text("Setup is optional. Copying replaces the iPhone clipboard with a temporary local credential. Only do this on your own device. Tap Setup on the keyboard to connect or disconnect; Full Access is required for online actions.") }
          .onAppear {
              saved = BridgeVault.read()
              address = saved?.endpoint.absoluteString ?? ""; mode = saved?.mode ?? .demo
          }
          .onDisappear { token = ""; pending = nil }
          .alert("Trust this writing bridge?", isPresented: $confirm) {
              Button("Save on this iPhone") {
                  guard let c = pending else { return }
                  defer { pending = nil; token = "" }
                  do {
                      try BridgeVault.save(c); saved = c; address = c.endpoint.absoluteString
                      status = "Saved. Copy setup, then paste and confirm it in the keyboard."
                  } catch { status = "Couldn’t save to this app’s Keychain. No configuration was transferred." }
              }
              Button("Cancel", role: .cancel) { pending = nil }
          } message: {
              Text("\(pending?.endpoint.absoluteString ?? "")\n\(pending?.mode.label ?? "")\nOnly confirmed excerpts go to this bridge and Google Gemini. Saving does not contact either.")
          }
    }
}
