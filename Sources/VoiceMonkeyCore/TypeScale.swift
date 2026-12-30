import CoreGraphics
import Foundation

public enum FontSizeChoice: String, Sendable {
    case small
    case regular
    case large
}

public enum TypeRole: Sendable {
    case screenTitle
    case homeHeader
    case rowTitle
    case body
    case sidebar
    case brand
    case caption
    case time
    case stamp
}

public enum TypeScale {
    public static func size(_ role: TypeRole, choice: FontSizeChoice) -> CGFloat {
        let table: [TypeRole: CGFloat]
        switch choice {
        case .small:
            table = [
                .screenTitle: 23, .homeHeader: 18, .rowTitle: 14, .body: 13,
                .sidebar: 12, .brand: 14, .caption: 11, .time: 13, .stamp: 11,
            ]
        case .regular:
            table = [
                .screenTitle: 26, .homeHeader: 20, .rowTitle: 16, .body: 14,
                .sidebar: 13, .brand: 15, .caption: 12, .time: 14, .stamp: 12,
            ]
        case .large:
            table = [
                .screenTitle: 30, .homeHeader: 23, .rowTitle: 18, .body: 16,
                .sidebar: 15, .brand: 17, .caption: 14, .time: 16, .stamp: 14,
            ]
        }
        let value = table[role] ?? 14
        if role == .caption { return max(value, 11) }
        if role == .body { return max(value, 12) }
        return value
    }
}
