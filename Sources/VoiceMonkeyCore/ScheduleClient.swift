import Foundation

public struct ScheduleClient: Sendable {
    public var baseURL: URL
    public var secret: String
    public var transport: any HTTPTransport

    public init(baseURL: URL, secret: String, transport: any HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.secret = secret
        self.transport = transport
    }

    public func snapshot() async throws -> ScheduleSnapshot {
        try await send(path: "v1/snapshot", method: "GET", body: nil)
    }

    public func create(_ draft: ScheduleDraft) async throws -> ScheduleRecord {
        try await send(path: "v1/schedules", method: "POST", body: try encode(draft))
    }

    public func update(id: String, draft: ScheduleDraft) async throws -> ScheduleRecord {
        try await send(path: "v1/schedules/\(id)", method: "PUT", body: try encode(draft))
    }

    public func delete(id: String) async throws {
        let response = try await performRequest(path: "v1/schedules/\(id)", method: "DELETE", body: nil)
        guard response.status == 200 || response.status == 204 else {
            throw failure(for: response)
        }
    }

    public func skip(id: String, at: Date) async throws {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let body = try JSONEncoder().encode(["at": formatter.string(from: at)])
        let response = try await performRequest(path: "v1/schedules/\(id)/skip", method: "POST", body: body)
        guard response.status == 200 || response.status == 204 else {
            throw failure(for: response)
        }
    }

    private func send<T: Decodable>(path: String, method: String, body: Data?) async throws -> T {
        let response = try await performRequest(path: path, method: method, body: body)
        guard response.status == 200 else {
            throw failure(for: response)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom(Self.decodeISO8601Date)
        do {
            return try decoder.decode(T.self, from: response.data)
        } catch {
            throw unreachable()
        }
    }

    private func performRequest(path: String, method: String, body: Data?) async throws -> HTTPResponse {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        request.setValue("VoiceMonkeyMenu/1.0", forHTTPHeaderField: "User-Agent")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        do {
            return try await transport.send(request)
        } catch {
            throw unreachable()
        }
    }

    private func encode(_ draft: ScheduleDraft) throws -> Data {
        try JSONEncoder().encode(draft)
    }

    private func failure(for response: HTTPResponse) -> UserFacingError {
        if response.status == 401 {
            return UserFacingError(message: "The schedule server rejected the secret")
        }
        guard response.status == 400 else { return unreachable() }
        let reason = String(decoding: response.data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return UserFacingError(message: reason.isEmpty ? "Invalid schedule" : reason)
    }

    private func unreachable() -> UserFacingError {
        UserFacingError(message: "Could not reach the schedule server")
    }

    @Sendable
    private static func decodeISO8601Date(_ decoder: Decoder) throws -> Date {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        if let date = parseISO8601(value) {
            return date
        }
        throw DecodingError.dataCorruptedError(
            in: container,
            debugDescription: "Expected an ISO-8601 timestamp"
        )
    }

    private static func parseISO8601(_ value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) {
            return date
        }
        let whole = ISO8601DateFormatter()
        whole.formatOptions = [.withInternetDateTime]
        return whole.date(from: value)
    }
}
