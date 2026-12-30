import XCTest
@testable import VoiceMonkeyCore

final class VoiceMonkeyClientTests: XCTestCase {
    func testListsOnlyRoutineTriggersSortedByName() async throws {
        let transport = RecordingTransport { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.absoluteString, "https://api-v3.voicemonkey.io/devices")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret-token")
            XCTAssertFalse(request.url?.absoluteString.contains("secret-token") == true)
            return HTTPResponse(status: 200, data: Data("""
            {"success":true,"data":[
              {"id":"kitchen-echo-3f7k2","name":"Kitchen Echo","capability":"speakers"},
              {"id":"zeta-routine","name":"Zeta","capability":"routines"},
              {"id":"vm-first-plug-fifteen-minutes-j5d94","name":"First plug","capability":"routines"}
            ]}
            """.utf8))
        }
        let client = VoiceMonkeyClient(token: "secret-token", transport: transport)
        let routines = try await client.routineTriggers()
        XCTAssertEqual(routines, [
            RoutineTrigger(id: "vm-first-plug-fifteen-minutes-j5d94", name: "First plug"),
            RoutineTrigger(id: "zeta-routine", name: "Zeta")
        ])
    }

    func testListRejectsInvalidToken() async {
        let transport = RecordingTransport { _ in
            HTTPResponse(status: 401, data: Data(#"{"error":"INVALID_TOKEN"}"#.utf8))
        }
        let client = VoiceMonkeyClient(token: "secret-token", transport: transport)
        do {
            _ = try await client.routineTriggers()
            XCTFail("Expected an error")
        } catch let error as UserFacingError {
            XCTAssertEqual(error.message, "API token was rejected")
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testTriggerSendsDeviceInBodyAndNotInURL() async throws {
        let transport = RecordingTransport { _ in
            HTTPResponse(status: 200, data: Data(#"{"success":true,"data":"OK"}"#.utf8))
        }
        let client = VoiceMonkeyClient(token: "secret-token", transport: transport)
        let status = await client.trigger(deviceID: "vm-first-plug-fifteen-minutes-j5d94")
        XCTAssertEqual(status, .success("Sent to Alexa"))
        let recorded = await transport.recordedRequests()
        let request = try XCTUnwrap(recorded.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "https://api-v3.voicemonkey.io/trigger")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret-token")
        XCTAssertFalse(request.url?.absoluteString.contains("secret-token") == true)
        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String])
        XCTAssertEqual(json, ["device": "vm-first-plug-fifteen-minutes-j5d94"])
    }

    func testTriggerErrorMapping() async {
        let cases: [(Int, String, String)] = [
            (401, #"{"error":"INVALID_TOKEN"}"#, "API token was rejected"),
            (401, #"{"error":"UNAUTHORIZED"}"#, "API token was rejected"),
            (404, #"{"error":"DEVICE_NOT_FOUND"}"#, "Routine no longer exists (reopen the menu to refresh)"),
            (429, #"{"error":"THROTTLED","lockoutUntil":"2026-12-11T00:00:00Z"}"#, "Too many requests; try again in a moment"),
            (429, #"{"error":"MONTHLY_QUOTA_EXCEEDED","periodEnd":"2026-12-11T00:00:00Z"}"#, "Monthly Voice Monkey quota is used up"),
            (500, #"{"error":"ALEXA_TRIGGER_FAILED"}"#, "Alexa did not accept the trigger")
        ]
        for (statusCode, body, message) in cases {
            let transport = RecordingTransport { _ in
                HTTPResponse(status: statusCode, data: Data(body.utf8))
            }
            let client = VoiceMonkeyClient(token: "secret-token", transport: transport)
            let status = await client.trigger(deviceID: "device")
            XCTAssertEqual(status, .failure(message), body)
        }
    }

    func testNonJSONAndNetworkFailuresShareOneMessage() async {
        let nonJSON = VoiceMonkeyClient(
            token: "secret-token",
            transport: RecordingTransport { _ in
                HTTPResponse(status: 200, data: Data("nope".utf8))
            }
        )
        let network = VoiceMonkeyClient(token: "secret-token", transport: ThrowingTransport())
        let nonJSONStatus = await nonJSON.trigger(deviceID: "device")
        let networkStatus = await network.trigger(deviceID: "device")
        XCTAssertEqual(nonJSONStatus, .failure("Could not reach Voice Monkey"))
        XCTAssertEqual(networkStatus, .failure("Could not reach Voice Monkey"))
    }

    func testURLProtocolStubMapsAcceptedTrigger() async {
        StubURLProtocol.reset()
        StubURLProtocol.responseStatus = 200
        StubURLProtocol.responseBody = Data(#"{"success":true,"data":"OK"}"#.utf8)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = VoiceMonkeyClient(
            token: "secret-token",
            transport: URLSessionTransport(session: URLSession(configuration: configuration))
        )
        let status = await client.trigger(deviceID: "vm-first-plug-fifteen-minutes-j5d94")
        XCTAssertEqual(status, .success("Sent to Alexa"))
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Authorization"), "Bearer secret-token")
        XCTAssertFalse(request?.url?.absoluteString.contains("secret-token") == true)
    }
}

actor RecordingTransport: HTTPTransport {
    private var stored: [URLRequest] = []
    private let handler: @Sendable (URLRequest) throws -> HTTPResponse

    init(handler: @escaping @Sendable (URLRequest) throws -> HTTPResponse) {
        self.handler = handler
    }

    func recordedRequests() -> [URLRequest] {
        stored
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        stored.append(request)
        return try handler(request)
    }
}

struct ThrowingTransport: HTTPTransport {
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        throw URLError(.cannotConnectToHost)
    }
}

final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    static var responseStatus = 200
    static var responseBody = Data()
    static var requests: [URLRequest] = []

    static func reset() {
        lock.lock()
        responseStatus = 200
        responseBody = Data()
        requests = []
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        Self.requests.append(request)
        let status = Self.responseStatus
        let body = Self.responseBody
        Self.lock.unlock()
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://api-v3.voicemonkey.io/trigger")!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
