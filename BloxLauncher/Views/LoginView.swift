// Blox Launcher for iOS — the login screen.
//
// Mirrors the PC launcher's login card (launcher.html): email /
// password, "Sign in with Google", "Create a Blox account". The
// library stays hidden until sign-in succeeds.
//
// Google sign-in (primary): opens the live Blox site in a sheet
// — the site's own "Sign in with Google" runs there — and the
// launcher signs in when the site's session appears. The owner's
// account is Google-only (no Blox password), so Google sign-in is
// not optional: it is the way he gets in.
// Google sign-in (fallback): "Having trouble?" runs the browser
// sign-in (ASWebAuthenticationSession + PKCE + signInWithIdp).
// It needs the Firebase iOS client ID (Config) — until Jeffery
// adds it, the button says so honestly.
import SwiftUI

struct LoginView: View {
    @EnvironmentObject var model: LauncherModel

    @State private var email = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isSigningIn = false
    @State private var isGoogleBusy = false
    @State private var showingGoogleSheet = false
    @State private var showingBrowserFallback = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Logo — the same tilted-square mark as the PC
                // launcher (gradient tile + "B").
                ZStack {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(LinearGradient(colors: [.bloxBlue, .bloxPurple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 72, height: 72)
                        .rotationEffect(.degrees(-8))
                    Text("B")
                        .font(.system(size: 40, weight: .black))
                        .foregroundStyle(.white)
                }
                .padding(.top, 56)

                Text("Sign in to Blox")
                    .font(.title2.bold())
                    .padding(.top, 16)
                Text("Use your Blox account — the same one you use on the Blox website.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.top, 4)

                VStack(spacing: 12) {
                    TextField("Email", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                }
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 28)
                .padding(.top, 24)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 28)
                        .padding(.top, 8)
                }

                Button {
                    Task { await signInWithEmail() }
                } label: {
                    if isSigningIn {
                        ProgressView().tint(.white)
                    } else {
                        Text("Sign in")
                            .font(.headline)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color.bloxPrimary)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .disabled(isSigningIn || isGoogleBusy)
                .padding(.horizontal, 28)
                .padding(.top, 16)

                HStack {
                    Rectangle().frame(height: 1).foregroundStyle(.secondary.opacity(0.3))
                    Text("or").font(.caption).foregroundStyle(.secondary)
                    Rectangle().frame(height: 1).foregroundStyle(.secondary.opacity(0.3))
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 16)

                Button {
                    showingGoogleSheet = true
                } label: {
                    Label("Sign in with Google", systemImage: "g.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .background(.white)
                .foregroundStyle(Color(.label))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
                .disabled(isSigningIn || isGoogleBusy)
                .padding(.horizontal, 28)

                Button("Having trouble signing in with Google?") {
                    Task { await signInWithBrowser() }
                }
                .font(.subheadline)
                .disabled(isSigningIn || isGoogleBusy)
                .padding(.top, 14)

                Text("Google sign-in opens the Blox website in a window — sign in there and you're in. Your account has no Blox password? Use Google: it works with a Google-only Blox account too.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                    .padding(.top, 16)

                Button("Don't have a Blox account yet? Create one") {
                    model.openCreateAccount()
                }
                .font(.footnote)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
        }
        .background(Color(.systemBackground))
        .sheet(isPresented: $showingGoogleSheet) {
            NavigationStack {
                GoogleAuthWebView { parsed in
                    showingGoogleSheet = false
                    Task { await completeGoogleSignIn(parsed) }
                }
                .navigationTitle("Sign in with Google")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingGoogleSheet = false }
                    }
                }
            }
        }
    }

    private func signInWithEmail() async {
        errorMessage = nil
        isSigningIn = true
        defer { isSigningIn = false }
        let result = await model.signIn(email: email, password: password)
        if case .failure(let message) = result {
            errorMessage = message
        }
        // On success the model publishes the session, and
        // ContentView flips to the library — nothing else to do.
    }

    private func completeGoogleSignIn(_ parsed: ParsedAuthUser) async {
        errorMessage = nil
        isGoogleBusy = true
        defer { isGoogleBusy = false }
        let result = await model.signInWithGoogle(parsed)
        if case .failure(let message) = result {
            errorMessage = message
        }
    }

    private func signInWithBrowser() async {
        errorMessage = nil
        isGoogleBusy = true
        defer { isGoogleBusy = false }
        do {
            let result = try await GoogleSignInService.signInWithBrowser()
            let signedIn = await model.signInWithBrowserResult(result)
            if case .failure(let message) = signedIn {
                errorMessage = message
            }
        } catch let error as GoogleSignInFallbackError {
            // A cancellation is not an error to show.
            if case .cancelled = error { return }
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "Couldn't sign in — check your connection and try again."
        }
    }
}
