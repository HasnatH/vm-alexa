import PhosphorSwift
import SwiftUI

enum PhosphorName {
    case house
    case list
    case calendarBlank
    case clockCounterClockwise
    case gearSix
    case play
    case pencilSimple
    case skipForward
    case trash
    case plus
    case arrowsClockwise
    case eye
    case eyeSlash
    case sunHorizon
    case dotsSixVertical
    case clock
    case key
    case mapPin
    case monitor
    case bell
    case circleHalf
    case info
    case caretDown
    case caretLeft
    case caretRight

    var icon: Ph {
        switch self {
        case .house: return .house
        case .list: return .list
        case .calendarBlank: return .calendarBlank
        case .clockCounterClockwise: return .clockCounterClockwise
        case .gearSix: return .gearSix
        case .play: return .play
        case .pencilSimple: return .pencilSimple
        case .skipForward: return .skipForward
        case .trash: return .trash
        case .plus: return .plus
        case .arrowsClockwise: return .arrowsClockwise
        case .eye: return .eye
        case .eyeSlash: return .eyeSlash
        case .sunHorizon: return .sunHorizon
        case .dotsSixVertical: return .dotsSixVertical
        case .clock: return .clock
        case .key: return .key
        case .mapPin: return .mapPin
        case .monitor: return .monitor
        case .bell: return .bell
        case .circleHalf: return .circleHalf
        case .info: return .info
        case .caretDown: return .caretDown
        case .caretLeft: return .caretLeft
        case .caretRight: return .caretRight
        }
    }
}

enum PhosphorWeight {
    case regular
    case fill
    case bold
}

struct PhosphorIcon: View {
    var name: PhosphorName
    var fill: Bool = false
    var weight: PhosphorWeight = .regular
    var size: CGFloat = 18
    var color: Color

    var body: some View {
        let resolved: PhosphorWeight = fill ? .fill : weight
        name.icon.weight(iconWeight(resolved))
            .color(color)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .clipped()
    }

    private func iconWeight(_ weight: PhosphorWeight) -> Ph.IconWeight {
        switch weight {
        case .regular: return .regular
        case .fill: return .fill
        case .bold: return .bold
        }
    }
}
