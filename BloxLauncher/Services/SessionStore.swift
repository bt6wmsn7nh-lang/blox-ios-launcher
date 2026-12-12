// Blox Launcher for iOS — the launcher session store.
//
// The iOS equivalent of the PC launcher's blox-session.json in
// userData (auth.js saveSession/loadSession/clearSession): the
// verified identity {uid, username, email, signedInAt}, written
// via .tmp + rename so a crash mid-write never leaves a
// half-written session behind. The ID token is never in it (it is
// used once at sign-in and expires after an hour anyway); the
// refresh token lives in the Keychain, not here.
import Foundation

enum SessionStore {
    private static let fileName = "blox-session.json"

    private static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("BloxLauncher", isDirectory: true)
    }

    private static var fileURL: URL { directory.appendingPathComponent(fileName) }

    /// The saved session, or nil when signed out / unreadable.
    /// A session without a uid or username is treated as no
    /// session (same guard as auth.js loadSession).
    static func loadSession() -> LauncherSession? {
        guard let data = try? Data(contentsOf: fileURL),
              let session = try? JSONDecoder().decode(LauncherSession.self, from: data),
              session.isValid else {
            return nil
        }
        return session
    }

    /// Save the session atomically (.tmp + rename).
    @discardableResult
    static func saveSession(_ session: LauncherSession) -> Bool {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(session)
            let tmp = fileURL.appendingPathExtension("tmp")
            try data.write(to: tmp, options: .atomic)
            // .atomic already writes safely, but rename keeps the
            // PC launcher's exact guarantee: the live file is only
            // ever replaced whole, never half-written.
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.removeItem(at: fileURL)
            }
            try FileManager.default.moveItem(at: tmp, to: fileURL)
            return true
        } catch {
            try? FileManager.default.removeItem(at: fileURL.appendingPathExtension("tmp"))
            return false
        }
    }

    /// Delete the session (sign-out). Succeeds silently when there
    /// is nothing to delete.
    static func clearSession() {
        try? FileManager.default.removeItem(at: fileURL)
        try? FileManager.default.removeItem(at: fileURL.appendingPathExtension("tmp"))
    }

    /// Where the downloaded Blox page lives (the iOS equivalent of
    /// the PC launcher's userData/blox/index.html).
    static var bloxDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("BloxLauncher/blox", isDirectory: true)
    }

    /// The downloaded page, or nil when nothing is installed.
    static var bloxPageURL: URL? {
        let url = bloxDirectory.appendingPathComponent("index.html")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
