import Foundation

public struct PlaceLookup: Sendable {
    public var transport: any HTTPTransport

    public init(transport: any HTTPTransport = URLSessionTransport()) {
        self.transport = transport
    }

    public func search(name: String) async throws -> PlaceMatch? {
        try await searchMatches(name: name).first
    }

    public func searchMatches(name: String) async throws -> [PlaceMatch] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "name", value: trimmed),
            URLQueryItem(name: "count", value: "8"),
        ]
        let request = URLRequest(url: components.url!)
        let response = try await transport.send(request)
        guard response.status == 200 else { return [] }
        let decoded = try JSONDecoder().decode(GeocodingResponse.self, from: response.data)
        return (decoded.results ?? []).compactMap { result in
            guard let timeZone = result.timezone, !timeZone.isEmpty else { return nil }
            return PlaceMatch(
                name: result.name,
                latitude: result.latitude,
                longitude: result.longitude,
                timeZone: timeZone,
                region: PlaceDisplay.region(admin1: result.admin1, country: result.country, name: result.name)
            )
        }
    }
}

private struct GeocodingResponse: Decodable {
    var results: [GeocodingResult]?
}

private struct GeocodingResult: Decodable {
    var name: String
    var latitude: Double
    var longitude: Double
    var timezone: String?
    var admin1: String?
    var country: String?
}
