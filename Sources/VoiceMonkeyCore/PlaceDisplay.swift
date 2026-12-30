import Foundation

public enum PlaceDisplay {
    public static func region(admin1: String?, country: String?, name: String) -> String {
        let parts = [admin1, country]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != name }
        return parts.joined(separator: ", ")
    }

    public static func label(name: String, region: String, timeZone: String) -> String {
        let place: String
        if region.isEmpty {
            place = name
        } else if let first = region.split(separator: ",").first {
            place = "\(name), \(first.trimmingCharacters(in: .whitespaces))"
        } else {
            place = "\(name), \(region)"
        }
        return "\(place) | \(timeZone)"
    }
}
