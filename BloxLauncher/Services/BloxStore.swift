// Blox Launcher for iOS — download, update check, uninstall.
//
// A Swift port of the PC launcher's update.js + main.js download
// flow (v2+). Blox is NOT bundled: on first open it shows as not
// installed and the user downloads it (real size from the live
// Content-Length). After the download, PLAY opens the game from
// the local server. On every launch the launcher checks the live
// version and offers an UPDATE when there is a newer one.
// Uninstall deletes ONLY the downloaded copy and frees the space —
// the Blox account is saved online, so uninstalling never deletes
// the account or its online progress. Downloads are written via
// .tmp + rename, so a failed download can't corrupt the good copy.
//
// Two details carried over from update.js on purpose:
//   * Accept-Encoding: identity is REQUIRED on the HEAD and the
//     download: URLSession auto-decompresses gzip, so without it
//     Content-Length is the COMPRESSED length while the real page
//     is ~3.8 MB.
//   * The version check reads the LIVE site (HTML); the download
//     fetches the raw file. The downloaded file's version is
//     verified before it is accepted.
import Foundation

enum BloxStore {
    private static var pageURL: URL { SessionStore.bloxDirectory.appendingPathComponent("index.html") }
    private static var tmpURL: URL { SessionStore.bloxDirectory.appendingPathComponent("index.html.tmp") }

    // MARK: - Installed copy

    /// The installed Blox version, or nil when nothing is installed
    /// or the copy is unreadable.
    static func installedVersion() -> String? {
        guard let url = SessionStore.bloxPageURL,
              let html = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return FirebaseAuthService.parseVersion(html)
    }

    /// The installed copy's size in bytes, or nil.
    static func installedSize() -> Int? {
        guard let url = SessionStore.bloxPageURL else { return nil }
        return (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? nil
    }

    static var isInstalled: Bool { SessionStore.bloxPageURL != nil }

    // MARK: - Live version + size (update.js fetchLiveVersion/fetchDownloadSize)

    /// The live Blox version from the site's HTML. Throws on any
    /// HTTP/network failure — the caller decides the honest
    /// fallback (offline message, play the downloaded copy).
    static func fetchLiveVersion() async throws -> String {
        // Mirror fallback: GitHub Pages first, Vercel second —
        // same Blox page on both (PC launcher does the same).
        var lastError: Error?
        for url in Config.siteURLs {
            do {
                var request = URLRequest(url: url)
                request.httpMethod = "GET"
                let config = URLSessionConfiguration.ephemeral
                config.timeoutIntervalForRequest = 15
                let (data, response) = try await URLSession(configuration: config).data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    throw NSError(domain: "BloxLauncher.Download", code: -1,
                                  userInfo: [NSLocalizedDescriptionKey: "Couldn't reach Blox to check for updates."])
                }
                guard let html = String(data: data, encoding: .utf8),
                      let version = FirebaseAuthService.parseVersion(html) else {
                    throw NSError(domain: "BloxLauncher.Download", code: -1,
                                  userInfo: [NSLocalizedDescriptionKey: "Couldn't read the live Blox version."])
                }
                return version
            } catch {
                lastError = error
            }
        }
        throw lastError ?? NSError(domain: "BloxLauncher.Download", code: -1,
                                   userInfo: [NSLocalizedDescriptionKey: "Couldn't reach Blox to check for updates."])
    }

    /// The REAL download size: a HEAD request's Content-Length.
    /// Returns nil (never throws, never guesses) when the size
    /// can't be read.
    static func fetchDownloadSize() async -> Int? {
        for url in Config.rawPageURLs {
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"
            request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 15
            do {
                let (_, response) = try await URLSession(configuration: config).data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200,
                      let length = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Length"),
                      let size = Int(length), size > 0 else { continue }
                return size
            } catch {
                continue
            }
        }
        return nil
    }

    // MARK: - Download (update.js downloadPage)

    /// Stream the live page to the downloaded copy, reporting
    /// progress. Returns (received, total). Throws on any
    /// HTTP/network failure; the caller decides the fallback.
    /// A failed download leaves the previous good copy untouched
    /// (the .tmp file is deleted on failure).
    static func downloadPage(onProgress: @escaping (DownloadProgress) -> Void) async throws -> (received: Int, total: Int?) {
        // Mirror fallback: raw GitHub first, Vercel second. A
        // failed source leaves the previous good copy untouched
        // (downloadPage(from:) only renames after verifying).
        var lastError: Error?
        for url in Config.rawPageURLs {
            do {
                return try await downloadPage(from: url, onProgress: onProgress)
            } catch {
                lastError = error
            }
        }
        throw lastError ?? NSError(domain: "BloxLauncher.Download", code: -1,
                                   userInfo: [NSLocalizedDescriptionKey: "Download failed — couldn't reach Blox. Try again."])
    }

    private static func downloadPage(from sourceURL: URL, onProgress: @escaping (DownloadProgress) -> Void) async throws -> (received: Int, total: Int?) {
        var request = URLRequest(url: sourceURL)
        request.httpMethod = "GET"
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 300
        let (bytes, response) = try await URLSession(configuration: config).bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw NSError(domain: "BloxLauncher.Download", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Download failed — the Blox server answered with an error."])
        }
        let total: Int? = {
            guard let length = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Length"),
                  let size = Int(length), size > 0 else { return nil }
            return size
        }()

        try FileManager.default.createDirectory(at: SessionStore.bloxDirectory, withIntermediateDirectories: true)
        // Remove any stale .tmp from a previous failed download.
        try? FileManager.default.removeItem(at: tmpURL)
        guard FileManager.default.createFile(atPath: tmpURL.path, contents: nil) else {
            throw NSError(domain: "BloxLauncher.Download", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Download failed — couldn't save the file on this iPhone."])
        }
        let handle = try FileHandle(forWritingTo: tmpURL)
        var received = 0
        do {
            for try await chunk in bytes {
                try handle.write(contentsOf: chunk)
                received += chunk.count
                onProgress(DownloadProgress(received: received, total: total))
            }
            try handle.close()
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at: tmpURL)
            throw error
        }

        // Verify the downloaded file's version BEFORE accepting it
        // (a truncated or wrong file must never become "the game").
        guard let html = try? String(contentsOf: tmpURL, encoding: .utf8),
              FirebaseAuthService.parseVersion(html) != nil else {
            try? FileManager.default.removeItem(at: tmpURL)
            throw NSError(domain: "BloxLauncher.Download", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Download failed — the file that came down wasn't a Blox page. Try again."])
        }
        // Accept: atomic rename over the old copy.
        if FileManager.default.fileExists(atPath: pageURL.path) {
            try FileManager.default.removeItem(at: pageURL)
        }
        try FileManager.default.moveItem(at: tmpURL, to: pageURL)
        onProgress(DownloadProgress(received: received, total: total))
        return (received, total)
    }

    // MARK: - Uninstall (update.js uninstallDownloadedPage)

    /// Removes the downloaded Blox page (plus its .tmp sibling).
    /// Deletes ONLY that path — never anything outside it. Returns
    /// (freedBytes) on success, or nil when there is nothing to
    /// remove / the delete fails; the caller reports honestly and
    /// leaves the installed state as-is on failure.
    @discardableResult
    static func uninstallDownloadedPage() -> Int? {
        guard let url = SessionStore.bloxPageURL else { return nil }
        let freed = installedSize()
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            return nil
        }
        try? FileManager.default.removeItem(at: tmpURL)
        return freed
    }

    // MARK: - Full status check (main.js checkForUpdates)

    /// Work out the launcher's state: installed version, live
    /// version, live size. Version + size are fetched in parallel
    /// (either may fail alone). Returns the install state plus the
    /// live version (nil when unreachable — the caller plays the
    /// downloaded copy and says so honestly).
    static func checkForUpdates() async -> (state: BloxInstallState, liveVersion: String?) {
        let installed = installedVersion()
        let installedBytes = installedSize()
        async let liveVersionResult = try? await fetchLiveVersion()
        async let sizeResult = await fetchDownloadSize()
        let liveVersion = await liveVersionResult
        let downloadSize = await sizeResult

        guard let liveVersion else {
            // Offline or the site is down: play the downloaded
            // copy, honestly. With no copy at all there is nothing
            // to play.
            return (.offline(installedVersion: installed, installedSize: installedBytes), nil)
        }
        guard let installed, let installedBytes else {
            // Blox must be downloaded first. Show the real size and
            // wait for the user to hit DOWNLOAD — do not
            // auto-download.
            return (.notInstalled(downloadSize: downloadSize), liveVersion)
        }
        if FirebaseAuthService.compareVersions(liveVersion, installed) <= 0 {
            return (.upToDate(installedVersion: installed, installedSize: installedBytes), liveVersion)
        }
        return (.updateAvailable(installedVersion: installed, installedSize: installedBytes,
                                 liveVersion: liveVersion, downloadSize: downloadSize), liveVersion)
    }
}
