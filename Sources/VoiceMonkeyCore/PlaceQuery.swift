import Foundation

public enum PlaceQuery {
    public static func shouldSearch(query: String, selectedName: String?) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return false }
        guard let selectedName else { return true }
        let selected = selectedName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed != selected
    }
}
