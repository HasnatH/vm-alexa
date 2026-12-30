import Foundation

public enum HomeCountdown {
    public static func label(until date: Date, now: Date) -> String {
        let remaining = max(0, Int(date.timeIntervalSince(now).rounded(.down)))
        if remaining >= 2 * 24 * 3600 {
            return "\(remaining / (24 * 3600)) days"
        }
        if remaining >= 24 * 3600 {
            return "1 day"
        }
        let hours = remaining / 3600
        let minutes = (remaining % 3600) / 60
        let seconds = remaining % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
}
