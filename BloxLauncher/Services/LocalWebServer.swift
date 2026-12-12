// Blox Launcher for iOS — the embedded local HTTP server.
//
// WHY A SERVER AT ALL: the downloaded Blox page must NOT be loaded
// with a file:// URL — localStorage and Firebase Auth do not
// persist reliably on file origins in WKWebView. Serving the page
// from http://127.0.0.1:<port>/ gives it a real http origin, so
// auth + localStorage work exactly like on the website. (Same
// reason the PC launcher loads the live site first and only falls
// back to a file.)
//
// WHY HAND-ROLLED: the brief's established choice, GCDWebServer,
// is ARCHIVED (verified Dec 5, 2026 — github.com/swisspol/
// GCDWebServer, archived, no longer maintained). The server's job
// here is tiny — serve ONE static file, GET/HEAD, everything else
// 404 — so it is ~150 lines on Network.framework's NWListener
// with zero third-party dependencies and nothing for Xcode to
// resolve. Swifter (httpswift/swifter, SPM, last update Mar 2024)
// was considered and passed over for the same reason: a whole
// dependency for a one-file server.
//
// The server binds the LOOPBACK interface only
// (requiredInterfaceType = .loopback): the page is never exposed
// on the LAN. App Transport Security does not apply to localhost,
// so no ATS exception is needed (Apple: ATS "doesn't apply to
// localhost"). The port is ephemeral (the system picks a free one)
// — no fixed-port collisions.
import Foundation
import Network

/// Serves the downloaded Blox page on http://127.0.0.1:<port>/.
final class LocalWebServer: @unchecked Sendable {

    /// The base URL the game view loads (nil until started).
    private(set) var baseURL: URL?

    var isRunning: Bool { baseURL != nil }

    private let queue = DispatchQueue(label: "com.blox.launcher.localserver")
    private var listener: NWListener?
    private var states: [ObjectIdentifier: ConnectionState] = [:]

    /// Per-connection receive buffer. Held on the server's serial
    /// queue, so there is no data race.
    private final class ConnectionState {
        var buffer = Data()
        let connection: NWConnection
        init(_ connection: NWConnection) { self.connection = connection }
    }

    /// Start the server. Resolves when the listener is ready (or
    /// throws if binding fails). Safe to call twice — the second
    /// call returns the running server's URL.
    func start() async throws -> URL {
        if let baseURL { return baseURL }
        return try await withCheckedThrowingContinuation { continuation in
            queue.async { [weak self] in
                guard let self else { return }
                var resumed = false
                func resumeOnce(_ result: Result<URL, Error>) {
                    guard !resumed else { return }
                    resumed = true
                    continuation.resume(with: result)
                }
                let parameters = NWParameters.tcp
                parameters.allowLocalEndpointReuse = true
                // Loopback only — never expose the page on the LAN.
                parameters.requiredInterfaceType = .loopback
                let listener = NWListener(using: parameters, on: nil)
                self.listener = listener
                listener.stateUpdateHandler = { [weak self] state in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        guard let port = listener.port else {
                            resumeOnce(.failure(NSError(domain: "BloxLauncher.Server", code: -1,
                                userInfo: [NSLocalizedDescriptionKey: "The local Blox server started but has no port."])))
                            return
                        }
                        let url = URL(string: "http://127.0.0.1:\(port.rawValue)/")!
                        self.baseURL = url
                        resumeOnce(.success(url))
                    case .failed(let error):
                        resumeOnce(.failure(error))
                    case .cancelled:
                        resumeOnce(.failure(NSError(domain: "BloxLauncher.Server", code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "The local Blox server stopped."])))
                    default:
                        break
                    }
                }
                listener.newConnectionHandler = { [weak self] connection in
                    self?.queue.async { self?.accept(connection) }
                }
                listener.start(queue: self.queue)
            }
        }
    }

    /// Stop the server and drop the base URL.
    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.listener?.cancel()
            self.listener = nil
            self.baseURL = nil
            for state in self.states.values { state.connection.cancel() }
            self.states.removeAll()
        }
    }

    // MARK: - Connections

    private func accept(_ connection: NWConnection) {
        let state = ConnectionState(connection)
        states[ObjectIdentifier(connection)] = state
        connection.stateUpdateHandler = { [weak self] newState in
            guard let self else { return }
            switch newState {
            case .ready:
                self.receive(on: connection)
            case .failed, .cancelled:
                self.queue.async { self.states.removeValue(forKey: ObjectIdentifier(connection)) }
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    /// Read until the request headers are complete
    /// (\r\n\r\n), then answer. Requests are GETs from WKWebView
    /// (a few hundred bytes, one TCP segment on localhost), but
    /// the loop handles the headers arriving in pieces.
    private func receive(on connection: NWConnection) {
        guard let state = states[ObjectIdentifier(connection)] else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty { state.buffer.append(data) }
            if let range = state.buffer.range(of: Data("\r\n\r\n".utf8)) {
                let headers = state.buffer[..<range.lowerBound]
                self.respond(to: headers, on: connection)
                return
            }
            if state.buffer.count > 65536 || isComplete || error != nil {
                connection.cancel()
                return
            }
            self.receive(on: connection)
        }
    }

    private func respond(to headers: Data, on connection: NWConnection) {
        defer { states.removeValue(forKey: ObjectIdentifier(connection)) }
        let headerText = String(data: headers, encoding: .utf8) ?? ""
        let firstLine = headerText.split(separator: "\r\n", maxSplits: 1).first.map(String.init) ?? ""
        let parts = firstLine.split(separator: " ")
        let method = parts.count > 0 ? String(parts[0]) : ""
        let path = parts.count > 1 ? String(parts[1]) : ""

        // The page is ONE file. "/" and "/index.html" serve it;
        // everything else (favicon.ico, stray requests) is a 404.
        let servesPage = (method == "GET" || method == "HEAD") && (path == "/" || path == "/index.html")
        if servesPage, let pageURL = SessionStore.bloxPageURL,
           let body = try? Data(contentsOf: pageURL) {
            let head = "HTTP/1.1 200 OK\r\n" +
                "Content-Type: text/html; charset=utf-8\r\n" +
                "Content-Length: \(body.count)\r\n" +
                "Connection: close\r\n\r\n"
            var response = Data(head.utf8)
            if method == "GET" { response.append(body) }
            send(response, on: connection)
            return
        }

        // No installed copy (or a path we don't serve): an honest
        // 404 page, not a hang. The game view never shows this in
        // normal use — Play is disabled until Blox is downloaded.
        let body = Data("<!DOCTYPE html><title>Blox</title><body style=\"background:#0f141c;color:#eef1f6;font-family:system-ui;padding:40px\"><h1>Blox isn't installed</h1><p>Open the Blox Launcher and download Blox first.</p></body>".utf8)
        let head = "HTTP/1.1 404 Not Found\r\n" +
            "Content-Type: text/html; charset=utf-8\r\n" +
            "Content-Length: \(body.count)\r\n" +
            "Connection: close\r\n\r\n"
        var response = Data(head.utf8)
        if method == "GET" { response.append(body) }
        send(response, on: connection)
    }

    private func send(_ data: Data, on connection: NWConnection) {
        connection.send(content: data, completion: .contentProcessed { [weak self] _ in
            // Connection: close — one request per connection, then
            // shut it down. WKWebView is fine with that.
            connection.cancel()
            self?.queue.async { self?.states.removeValue(forKey: ObjectIdentifier(connection)) }
        })
    }
}
