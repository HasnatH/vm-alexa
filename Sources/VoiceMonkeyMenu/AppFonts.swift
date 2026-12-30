import AppKit
import CoreText
import SwiftUI
import VoiceMonkeyCore

enum AppFonts {
    static func register() {
        let names = [
            "PlusJakartaSans-Regular",
            "PlusJakartaSans-Medium",
            "PlusJakartaSans-SemiBold",
            "PlusJakartaSans-Bold",
            "IBMPlexSans-Regular",
            "IBMPlexSans-Medium",
        ]
        for name in names {
            guard let url = fontURL(name) else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    static var choice: FontSizeChoice {
        FontSizeSettings().choice
    }

    static func ui(_ role: TypeRole, weight: Font.Weight = .regular, choice: FontSizeChoice = AppFonts.choice) -> Font {
        let size = TypeScale.size(role, choice: choice)
        let face: String
        switch weight {
        case .bold, .heavy, .black:
            face = "PlusJakartaSans-Bold"
        case .semibold:
            face = "PlusJakartaSans-SemiBold"
        case .medium:
            face = "PlusJakartaSans-Medium"
        default:
            face = "PlusJakartaSans-Regular"
        }
        return .custom(face, size: size)
    }

    static func numeric(_ role: TypeRole, weight: Font.Weight = .regular, choice: FontSizeChoice = AppFonts.choice) -> Font {
        let size = TypeScale.size(role, choice: choice)
        let face = (weight == .medium || weight == .semibold || weight == .bold) ? "IBMPlexSans-Medium" : "IBMPlexSans-Regular"
        return .custom(face, size: size)
    }

    private static func fontURL(_ name: String) -> URL? {
        let file = "\(name).ttf"
        if let url = Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts") {
            return url
        }
        if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
            return url
        }
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("Fonts").appendingPathComponent(file)
        if let bundled, FileManager.default.fileExists(atPath: bundled.path) {
            return bundled
        }
        return nil
    }
}
