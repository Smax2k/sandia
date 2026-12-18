import Foundation
import Network

/// Tiny loopback HTTP API for local clients (the Stream Deck plugin):
///
///   GET  /state   -> ControlState JSON
///   POST /adjust  {"deltaPercent": 5} -> ControlState JSON
///   POST /toggle  {"enabled": true}?  -> ControlState JSON
///
/// Bound to 127.0.0.1 only and gated by a per-install token in the
/// `X-Sandia-Token` header, so a web page cannot silently drive it.
final class ControlServer {
    static let defaultPort: UInt16 = 47820

    private let service: ControlService
    private let token: String
    private let queue = DispatchQueue(label: "fr.jbahu.sandia.control")
    private var listener: NWListener?

    init(service: ControlService, token: String? = nil) throws {
        self.service = service
        self.token = try token ?? ControlToken.loadOrCreate()
    }

    func start(port: UInt16 = ControlServer.defaultPort) {
        stop()
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return }
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: nwPort)
        do {
            let listener = try NWListener(using: parameters)
            listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
            listener.stateUpdateHandler = { state in
                if case .failed(let error) = state {
                    NSLog("Sandia control server failed: \(error)")
                }
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            NSLog("Sandia control server unavailable: \(error)")
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - Connections

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, isComplete, error in
            guard let self else { connection.cancel(); return }
            var next = buffer
            if let data { next.append(data) }
            if next.count > 16_384 {
                self.send(status: 400, reason: "Bad Request", body: ["error": "request too large"], on: connection)
                return
            }
            switch ControlHTTPRequest.parse(next) {
            case .request(let request):
                self.handle(request, on: connection)
            case .invalid:
                self.send(status: 400, reason: "Bad Request", body: ["error": "bad request"], on: connection)
            case .incomplete:
                if isComplete || error != nil {
                    self.send(status: 400, reason: "Bad Request", body: ["error": "incomplete request"], on: connection)
                } else {
                    self.receive(on: connection, buffer: next)
                }
            }
        }
    }

    private func isAuthorized(_ request: ControlHTTPRequest) -> Bool {
        guard let provided = request.headers["x-sandia-token"] else { return false }
        let given = Array(provided.utf8)
        let expected = Array(token.utf8)
        guard given.count == expected.count else { return false }
        var difference: UInt8 = 0
        for index in given.indices {
            difference |= given[index] ^ expected[index]
        }
        return difference == 0
    }

    private func handle(_ request: ControlHTTPRequest, on connection: NWConnection) {
        guard isAuthorized(request) else {
            send(status: 401, reason: "Unauthorized", body: ["error": "unauthorized"], on: connection)
            return
        }
        // Preferences, engine and the SwiftUI panel all live on the main thread.
        DispatchQueue.main.async { [weak self] in
            guard let self else { connection.cancel(); return }
            let response = self.route(request)
            self.send(status: response.status, reason: response.reason, data: response.data, on: connection)
        }
    }

    // MARK: - Routes

    private struct Response {
        let status: Int
        let reason: String
        let data: Data
    }

    private struct AdjustRequest: Decodable {
        let deltaPercent: Double
    }

    private struct ToggleRequest: Decodable {
        let enabled: Bool?
    }

    private func route(_ request: ControlHTTPRequest) -> Response {
        switch (request.method, request.path) {
        case ("GET", "/state"):
            return json(200, "OK", service.state())
        case ("POST", "/adjust"):
            guard let body = try? JSONDecoder().decode(AdjustRequest.self, from: request.body),
                  body.deltaPercent.isFinite else {
                return error(400, "Bad Request", "invalid deltaPercent")
            }
            return json(200, "OK", service.adjustActive(byPercent: body.deltaPercent))
        case ("POST", "/toggle"):
            if let body = try? JSONDecoder().decode(ToggleRequest.self, from: request.body),
               let enabled = body.enabled {
                return json(200, "OK", service.setEnabled(enabled))
            }
            return json(200, "OK", service.toggleEnabled())
        default:
            if ["/state", "/adjust", "/toggle"].contains(request.path) {
                return error(405, "Method Not Allowed", "method not allowed")
            }
            return error(404, "Not Found", "not found")
        }
    }

    private func json(_ status: Int, _ reason: String, _ state: ControlState) -> Response {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = (try? encoder.encode(state)) ?? Data("{}".utf8)
        return Response(status: status, reason: reason, data: data)
    }

    private func error(_ status: Int, _ reason: String, _ message: String) -> Response {
        let data = (try? JSONSerialization.data(withJSONObject: ["error": message])) ?? Data("{}".utf8)
        return Response(status: status, reason: reason, data: data)
    }

    // MARK: - Responses

    private func send(status: Int, reason: String, body: [String: String], on connection: NWConnection) {
        let data = (try? JSONSerialization.data(withJSONObject: body)) ?? Data("{}".utf8)
        send(status: status, reason: reason, data: data, on: connection)
    }

    private func send(status: Int, reason: String, data: Data, on connection: NWConnection) {
        let head = "HTTP/1.1 \(status) \(reason)\r\n"
            + "Content-Type: application/json; charset=utf-8\r\n"
            + "Content-Length: \(data.count)\r\n"
            + "Cache-Control: no-store\r\n"
            + "Connection: close\r\n\r\n"
        var response = Data(head.utf8)
        response.append(data)
        connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
    }
}

// MARK: - Request parsing

private struct ControlHTTPRequest {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data

    enum ParseOutcome {
        case incomplete
        case invalid
        case request(ControlHTTPRequest)
    }

    static func parse(_ data: Data) -> ParseOutcome {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerRange = data.range(of: separator) else { return .incomplete }
        let head = data.subdata(in: data.startIndex..<headerRange.lowerBound)
        guard let headText = String(data: head, encoding: .utf8) else { return .invalid }
        let lines = headText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return .invalid }
        let parts = requestLine.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard parts.count == 3 else { return .invalid }
        let method = String(parts[0])
        let target = String(parts[1])
        guard target.hasPrefix("/") else { return .invalid }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }

        let length: Int
        if let rawLength = headers["content-length"] {
            guard let parsed = Int(rawLength), parsed >= 0, parsed <= 8192 else { return .invalid }
            length = parsed
        } else {
            length = 0
        }

        let bodyStartOffset = data.distance(from: data.startIndex, to: headerRange.upperBound)
        guard data.count >= bodyStartOffset + length else { return .incomplete }
        let bodyStart = headerRange.upperBound
        let bodyEnd = data.index(bodyStart, offsetBy: length)
        let path = String(target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        return .request(ControlHTTPRequest(method: method,
                                           path: path,
                                           headers: headers,
                                           body: data.subdata(in: bodyStart..<bodyEnd)))
    }
}
