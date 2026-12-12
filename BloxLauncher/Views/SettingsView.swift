// Blox Launcher for iOS — settings.
//
// Account, versions, storage, privacy, sign out. Sign out is
// the same operation as on the PC launcher: it deletes the
// stored refresh token (Keychain) and the session, so the next
// Play does not restore a session.
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: LauncherModel
    @Environment(\.dismiss) private var dismiss

    @State private var showingSignOutConfirm = false
    @State private var showingPrivacy = false
    @State private var showingUninstallConfirm = false

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    if let session = model.session {
                        LabeledContent("Signed in as", value: session.username)
                        if let email = session.email {
                            LabeledContent("Email", value: email)
                        }
                    } else {
                        Text("Not signed in")
                    }
                }

                Section("Blox") {
                    LabeledContent("Installed version", value: model.installState.installedVersion.map { "v\($0)" } ?? "Not installed")
                    LabeledContent("Latest version online", value: model.liveVersion.map { "v\($0)" } ?? "Unknown")
                    if let size = model.installState.installedSize {
                        LabeledContent("Download size", value: FirebaseAuthService.formatBytes(size) ?? "?")
                    }
                    LabeledContent("Launcher version", value: appVersion)
                }

                Section {
                    Button("Check for updates") {
                        Task { await model.checkForUpdates() }
                    }
                    .disabled(model.isDownloading || model.isChecking)

                    if model.installState.installedVersion != nil {
                        Button("Uninstall Blox", role: .destructive) {
                            showingUninstallConfirm = true
                        }
                        .disabled(model.isDownloading)
                    }
                }

                Section {
                    Button("Privacy Policy") {
                        showingPrivacy = true
                    }
                }

                Section {
                    Button("Sign out", role: .destructive) {
                        showingSignOutConfirm = true
                    }
                } footer: {
                    Text("Signing out deletes the stored Blox sign-in from this iPhone. Your Blox account is saved online — it is not deleted. The next Play will not sign you in automatically.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Sign out of Blox?", isPresented: $showingSignOutConfirm) {
                Button("Sign out", role: .destructive) {
                    model.signOut()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your saved Blox sign-in will be removed from this iPhone.")
            }
            .alert("Uninstall Blox?", isPresented: $showingUninstallConfirm) {
                Button("Uninstall", role: .destructive) {
                    model.uninstall()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the downloaded Blox file from this iPhone. Your Blox account is saved online, so uninstalling does not delete your account or your online progress.")
            }
            .sheet(isPresented: $showingPrivacy) {
                NavigationStack {
                    PrivacyPolicyView()
                        .navigationTitle("Privacy Policy")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { showingPrivacy = false }
                            }
                        }
                }
            }
        }
    }
}

/// The privacy policy, shown from the bundled text file
/// (BloxLauncher/PrivacyPolicy.txt — the same text as
/// docs/PRIVACY-POLICY.md).
struct PrivacyPolicyView: View {
    private var text: String {
        if let url = Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "txt"),
           let loaded = try? String(contentsOf: url, encoding: .utf8) {
            return loaded
        }
        return "The privacy policy could not be loaded. It is available in the Blox Launcher repository at docs/PRIVACY-POLICY.md."
    }

    var body: some View {
        ScrollView {
            Text(text)
                .font(.body)
                .padding()
        }
    }
}
