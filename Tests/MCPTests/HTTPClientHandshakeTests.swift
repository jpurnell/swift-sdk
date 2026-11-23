@preconcurrency import Foundation
import Testing

@testable import MCP

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

#if swift(>=6.1)

    /// What the stub server saw, in order.
    private actor Seen {
        struct Entry: Sendable {
            let method: String
            let header: String?
            let declared: String?
        }
        private(set) var entries: [Entry] = []
        func add(_ entry: Entry) { entries.append(entry) }
    }

    extension HTTPClientTransportTests {
        #if !canImport(FoundationNetworking)

            /// A stub that behaves like a conforming `2026-07-28` server toward a request that
            /// carries the `2026-07-28` header on a method that revision removed (HTTP 404,
            /// JSON-RPC -32601), and like a `2025-11-25` server otherwise.
            private func installRevisionAwareStub(seen: Seen, negotiated: String) async {
                let endpoint = testEndpoint
                await MockURLProtocol.requestHandlerStorage.setHandler {
                    (request: URLRequest) in
                    let header = request.value(forHTTPHeaderField: "MCP-Protocol-Version")
                    let body = request.readBody() ?? Data()
                    let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
                    let method = json?["method"] as? String ?? "(none)"
                    let params = json?["params"] as? [String: Any]
                    await seen.add(
                        .init(
                            method: method, header: header,
                            declared: params?["protocolVersion"] as? String))

                    func reply(_ status: Int, _ object: [String: Any]?) throws -> (
                        HTTPURLResponse, Data
                    ) {
                        let data = try object.map { try JSONSerialization.data(withJSONObject: $0) } ?? Data()
                        return (
                            testHTTPResponse(
                                url: endpoint, statusCode: status,
                                headers: ["Content-Type": "application/json"]),
                            data
                        )
                    }

                    let removedIn2026 = ["initialize", "notifications/initialized", "ping"]
                    if header == "2026-07-28", removedIn2026.contains(method) {
                        return try reply(
                            404,
                            [
                                "jsonrpc": "2.0", "id": json?["id"] ?? NSNull(),
                                "error": [
                                    "code": -32601,
                                    "message": "'\(method)' was removed in 2026-07-28",
                                ],
                            ])
                    }
                    switch method {
                    case "initialize":
                        return try reply(
                            200,
                            [
                                "jsonrpc": "2.0", "id": json?["id"] ?? NSNull(),
                                "result": [
                                    "protocolVersion": negotiated,
                                    "capabilities": ["tools": [String: String]()],
                                    "serverInfo": ["name": "Stub", "version": "0"],
                                ],
                            ])
                    case "tools/list":
                        return try reply(
                            200,
                            [
                                "jsonrpc": "2.0", "id": json?["id"] ?? NSNull(),
                                "result": ["tools": [Any]()],
                            ])
                    default:
                        return try reply(202, nil)
                    }
                }
            }

            @Test(
                "A default Client over a default HTTPClientTransport connects to a server that refuses a 2026-07-28 initialize",
                .httpClientTransportSetup, .timeLimit(.minutes(1)))
            func defaultClientHandshakeIsNotTaggedWithARevisionWithoutAHandshake() async throws {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [MockURLProtocol.self]
                let transport = HTTPClientTransport(
                    endpoint: testEndpoint, configuration: configuration, streaming: false)
                let seen = Seen()
                await installRevisionAwareStub(seen: seen, negotiated: "2025-11-25")

                let client = Client(name: "T", version: "1")
                let result = try await client.connect(transport: transport)
                #expect(result.protocolVersion == "2025-11-25")
                _ = try await client.listTools()
                await client.disconnect()

                let entries = await seen.entries
                let initialize = entries.first { $0.method == "initialize" }
                #expect(initialize?.header != "2026-07-28")
                #expect(initialize?.header == "2025-11-25")
                #expect(initialize?.declared == "2025-11-25")
                let later = entries.filter { $0.method != "initialize" }
                #expect(!later.isEmpty)
                #expect(later.allSatisfy { $0.header == "2025-11-25" })
            }

            @Test(
                "Later requests carry the negotiated version, whichever the server picks",
                .httpClientTransportSetup, .timeLimit(.minutes(1)))
            func laterRequestsCarryTheNegotiatedVersion() async throws {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [MockURLProtocol.self]
                let transport = HTTPClientTransport(
                    endpoint: testEndpoint, configuration: configuration, streaming: false)
                let seen = Seen()
                await installRevisionAwareStub(seen: seen, negotiated: "2025-03-26")

                let client = Client(name: "T", version: "1")
                _ = try await client.connect(transport: transport)
                _ = try await client.listTools()
                await client.disconnect()

                let later = await seen.entries.filter { $0.method != "initialize" }
                #expect(!later.isEmpty)
                #expect(later.allSatisfy { $0.header == "2025-03-26" })
            }

            @Test(
                "A transport explicitly set to 2026-07-28 still does not tag the handshake with it",
                .httpClientTransportSetup, .timeLimit(.minutes(1)))
            func explicitlyNewTransportIsLoweredForTheHandshake() async throws {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [MockURLProtocol.self]
                let transport = HTTPClientTransport(
                    endpoint: testEndpoint, configuration: configuration, streaming: false,
                    protocolVersion: Version.latest)
                let seen = Seen()
                await installRevisionAwareStub(seen: seen, negotiated: "2025-11-25")

                let client = Client(name: "T", version: "1")
                _ = try await client.connect(transport: transport)
                await client.disconnect()

                let entries = await seen.entries
                #expect(entries.first?.method == "initialize")
                #expect(entries.first?.header == "2025-11-25")
            }

            @Test("The handshake revision is the newest one that has a handshake")
            func handshakeRevisionIsNewestWithAHandshake() async {
                let transport = HTTPClientTransport(endpoint: testEndpoint)
                #expect(await transport.protocolVersion == Version.latestWithHandshake)
                #expect(Version.latestWithHandshake == "2025-11-25")
                #expect(Version.supported.contains(Version.latestWithHandshake))
                #expect(Version.latestWithHandshake < Version.latest)
            }
        #endif  // !canImport(FoundationNetworking)
    }
#endif  // swift(>=6.1)
