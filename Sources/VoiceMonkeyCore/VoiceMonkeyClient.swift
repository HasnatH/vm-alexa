import Foundation

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponse
}

public struct HTTPResponse: Sendable, Equatable {
    public var status: Int
    public var data: Data

    public init(status: Int, data: Data) {
        self.status = status
        self.data = data
    }
}

public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return HTTPResponse(status: status, data: data)
    }
}

public struct RoutineTrigger: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public enum RoutineStatus: Equatable, Sendable {
    case idle
    case triggering
    case success(String)
    case failure(String)
}

public struct UserFacingError: Error, Equatable {
    public var message: String

    public init(message: String) {
        self.message = message
    }
}

public struct VoiceMonkeyClient: Sendable {
    public var token: String
    public var transport: any HTTPTransport
    public var baseURL: URL

    public init(
        token: String,
        transport: any HTTPTransport = URLSessionTransport(),
        baseURL: URL = URL(string: "https://api-v3.voicemonkey.io")!
    ) {
        self.token = token
        self.transport = transport
        self.baseURL = baseURL
    }

    public func routineTriggers() async throws -> [RoutineTrigger] {
        let response: HTTPResponse
        do {
            response = try await transport.send(makeRequest(path: "devices", method: "GET", body: nil))
        } catch {
            throw UserFacingError(message: Self.unreachable)
        }
        if let message = Self.failureMessage(httpStatus: response.status, data: response.data) {
            throw UserFacingError(message: message)
        }
        return try Self.routines(from: response.data)
    }

    public func trigger(deviceID: String) async -> RoutineStatus {
        do {
            let body = try JSONSerialization.data(withJSONObject: ["device": deviceID])
            let response = try await transport.send(makeRequest(path: "trigger", method: "POST", body: body))
            if let message = Self.failureMessage(httpStatus: response.status, data: response.data) {
                return .failure(message)
            }
            return .success("Sent to Alexa")
        } catch {
            return .failure(Self.unreachable)
        }
    }

    private func makeRequest(path: String, method: String, body: Data?) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private static let unreachable = "Could not reach Voice Monkey"

    static func failureMessage(httpStatus: Int, data: Data) -> String? {
        if httpStatus == 200, isSuccess(data) {
            return nil
        }
        let code = errorCode(from: data)
        switch (httpStatus, code) {
        case (401, _):
            return "API token was rejected"
        case (404, _):
            return "Routine no longer exists (reopen the menu to refresh)"
        case (429, "MONTHLY_QUOTA_EXCEEDED"):
            return "Monthly Voice Monkey quota is used up"
        case (429, _):
            return "Too many requests; try again in a moment"
        case (500, _):
            return "Alexa did not accept the trigger"
        default:
            return unreachable
        }
    }

    static func routines(from data: Data) throws -> [RoutineTrigger] {
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let devices = json["data"] as? [[String: Any]]
        else {
            throw UserFacingError(message: unreachable)
        }
        let routines = devices.compactMap { device -> RoutineTrigger? in
            guard
                let id = device["id"] as? String,
                let name = device["name"] as? String,
                device["capability"] as? String == "routines"
            else {
                return nil
            }
            return RoutineTrigger(id: id, name: name)
        }
        return routines.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private static func isSuccess(_ data: Data) -> Bool {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return json["success"] as? Bool == true
    }

    private static func errorCode(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["error"] as? String
    }
}
