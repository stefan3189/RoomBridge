// Minimal HTTP stream server, reachable only from this Mac.
// The URL contains a random token, so websites and other local programs cannot guess it.

import Foundation
import Network

final class StreamServer {
    private struct Client {
        let connection: NWConnection
        var pendingBytes = 0
    }

    private static let preferredPort: UInt16 = 8765
    private static let maxPendingBytes = 512 * 1024

    private let token: String
    private let queue = DispatchQueue(label: "roombridge.server")
    private var listener: NWListener?
    private var clients: [ObjectIdentifier: Client] = [:]
    private(set) var url: String?

    init(token: String) { self.token = token }

    private var path: String { "/\(token)/roombridge.aac" }

    /// Uses the preferred port, or any free port when that one is taken.
    func start() throws {
        stop()
        do { try listen(on: NWEndpoint.Port(rawValue: Self.preferredPort)!) } catch { try listen(on: .any) }
    }

    private func listen(on port: NWEndpoint.Port) throws {
        let params = NWParameters.tcp
        params.requiredInterfaceType = .loopback
        let l = try NWListener(using: params, on: port)
        let settled = DispatchSemaphore(value: 0)
        l.stateUpdateHandler = { state in
            switch state {
            case .ready, .failed, .waiting, .cancelled: settled.signal()
            default: break
            }
        }
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        l.start(queue: queue)
        guard settled.wait(timeout: .now() + 3) == .success, case .ready = l.state, let actual = l.port else {
            l.cancel()
            throw BridgeError(String(localized: "The local audio stream could not be started."))
        }
        listener = l
        url = "http://127.0.0.1:\(actual.rawValue)\(path)"
    }

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, _, error in
            guard let self, error == nil, let data else { conn.cancel(); return }
            let parts = String(decoding: data, as: UTF8.self)
                .prefix { $0 != "\r\n" && $0 != "\n" }.split(separator: " ")
            guard parts.count >= 2, parts[0] == "GET" || parts[0] == "HEAD", parts[1] == self.path else {
                conn.send(content: Data("HTTP/1.0 404 Not Found\r\nConnection: close\r\n\r\n".utf8),
                          completion: .contentProcessed { _ in conn.cancel() })
                return
            }
            let header = "HTTP/1.0 200 OK\r\nContent-Type: audio/aac\r\nCache-Control: no-store\r\n" +
                         "Connection: close\r\nicy-name: RoomBridge\r\n\r\n"
            let headOnly = parts[0] == "HEAD"
            conn.send(content: Data(header.utf8), completion: .contentProcessed { _ in
                if headOnly { conn.cancel() }
            })
            if !headOnly { self.clients[ObjectIdentifier(conn)] = Client(connection: conn) }
        }
    }

    /// `data` always holds whole AAC frames, so skipping a block for a client that has
    /// stopped reading (paused) keeps the stream valid and the memory use bounded.
    func broadcast(_ data: Data) {
        queue.async {
            for (key, client) in self.clients where client.pendingBytes < Self.maxPendingBytes {
                self.clients[key]?.pendingBytes += data.count
                client.connection.send(content: data, completion: .contentProcessed { [weak self] err in
                    self?.clients[key]?.pendingBytes -= data.count
                    if err != nil {
                        client.connection.cancel()
                        self?.clients.removeValue(forKey: key)
                    }
                })
            }
        }
    }

    func stop() {
        queue.sync {
            clients.values.forEach { $0.connection.cancel() }
            clients.removeAll()
            listener?.cancel()
            listener = nil
        }
        url = nil
    }
}
