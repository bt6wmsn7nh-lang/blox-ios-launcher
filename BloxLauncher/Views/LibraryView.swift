// Blox Launcher for iOS — the library.
//
// ONE compact Blox card, not a full-page hero — the iOS version
// of the PC launcher's library (launcher.html). The card shows
// the installed version, the latest version, the real sizes, one
// action button (DOWNLOAD / PLAY), the status line, the download
// progress bar, and Check for updates / Uninstall. The top bar
// shows who is signed in; Settings lives behind the gear.
import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var model: LauncherModel
    @State private var showingUninstallConfirm = false
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("LIBRARY")
                        .font(.caption.bold())
                        .tracking(2)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                        .padding(.bottom, 12)

                    // ---- the Blox card ----
                    VStack(alignment: .leading, spacing: 0) {
                        // Cover: gradient + logo + BLOX + pill.
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 13)
                                    .fill(Color.white.opacity(0.16))
                                    .frame(width: 54, height: 54)
                                    .rotationEffect(.degrees(-8))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 13)
                                            .stroke(Color.white.opacity(0.35), lineWidth: 2)
                                            .rotationEffect(.degrees(-8))
                                    )
                                Text("B")
                                    .font(.system(size: 32, weight: .black))
                                    .foregroundStyle(.white)
                            }
                            Text("BLOX")
                                .font(.system(size: 30, weight: .black))
                                .tracking(3)
                                .foregroundStyle(.white)
                            Spacer()
                            Text(model.installState.installedVersion == nil ? "NOT INSTALLED" : "INSTALLED")
                                .font(.caption2.bold())
                                .tracking(1)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.black.opacity(0.28))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .background(LinearGradient(colors: [Color(red: 0.07, green: 0.19, blue: 0.37), .bloxBlue, .bloxPurple],
                                                   startPoint: .leading, endPoint: .trailing))

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text("Blox")
                                    .font(.title3.bold())
                                Text("Installed: \(model.installState.installedVersion.map { "v\($0)" } ?? "—")  ·  Latest online: \(model.liveVersion.map { "v\($0)" } ?? "—")")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            Text(sizeLine)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)

                            actionButton

                            Text(model.status.message)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(minHeight: 20, alignment: .leading)

                            if model.isDownloading, let progress = model.downloadProgress {
                                ProgressView(value: Double(progress.percent), total: 100)
                                    .tint(.bloxPurple)
                            }

                            HStack(spacing: 14) {
                                Button("Check for updates") {
                                    Task { await model.checkForUpdates() }
                                }
                                .buttonStyle(.bordered)
                                .disabled(model.isDownloading || model.isChecking)

                                if model.installState.installedVersion != nil {
                                    Button("Uninstall Blox") {
                                        showingUninstallConfirm = true
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(.red)
                                    .disabled(model.isDownloading)
                                }

                                Spacer()
                                Text("Blox downloads through this launcher — you always get the latest version.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: 160, alignment: .trailing)
                            }
                        }
                        .padding(18)
                    }
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                }
                .padding(.horizontal, 20)
            }
            .navigationTitle("Blox Launcher")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showingSettings = true } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
                    .environmentObject(model)
            }
            .alert("Uninstall Blox?", isPresented: $showingUninstallConfirm) {
                Button("Uninstall", role: .destructive) { model.uninstall() }
                Button("Cancel", role: .cancel) {}
            } message: {
                let freed = model.installState.installedSize.flatMap(FirebaseAuthService.formatBytes) ?? "the downloaded file"
                Text("This removes the downloaded Blox file from this iPhone and frees \(freed).\n\nYour Blox account is saved online, so uninstalling does not delete your account or your online progress.")
            }
        }
    }

    // Storage, honestly: real download size + real installed size.
    private var sizeLine: String {
        let state = model.installState
        if let size = state.installedSize {
            return "Installed: \(FirebaseAuthService.formatBytes(size) ?? "?") on this iPhone"
        }
        if case .notInstalled(let downloadSize) = state, let size = downloadSize {
            return "Download size: \(FirebaseAuthService.formatBytes(size) ?? "?")"
        }
        return "Download size: unknown — will show when the download starts"
    }

    // The one action button: DOWNLOAD / PLAY. (Updates download
    // automatically when a newer version is found, with progress —
    // there is no separate UPDATE button state to click.)
    @ViewBuilder
    private var actionButton: some View {
        switch model.installState {
        case .notInstalled(let downloadSize):
            Button {
                Task { await model.download() }
            } label: {
                Text("⬇ DOWNLOAD BLOX" + (downloadSize.flatMap(FirebaseAuthService.formatBytes).map { "  ·  \($0)" } ?? ""))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
            }
            .background(Color.bloxGreen)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .disabled(model.isDownloading || model.isChecking)
        case .upToDate, .updateAvailable, .offline:
            Button {
                Task { await model.play() }
            } label: {
                Text("▶ PLAY")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
            }
            .background(Color.bloxPrimary)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .disabled(!model.installState.canPlay || model.isDownloading)
        }
    }
}
