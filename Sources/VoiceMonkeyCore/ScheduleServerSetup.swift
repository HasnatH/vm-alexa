import Foundation

public enum ScheduleServerSetup {
    public enum SecretConfirmation: Equatable {
        case success(String)
        case failure(String)
    }

    public static func workerURL(fromDeployOutput output: String) -> String? {
        let pattern = #"https://[A-Za-z0-9.-]+\.workers\.dev"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(output.startIndex..<output.endIndex, in: output)
        let matches = regex.matches(in: output, range: range)
        for match in matches.reversed() {
            guard let swiftRange = Range(match.range, in: output) else { continue }
            let url = String(output[swiftRange])
            if url.contains("voice-monkey-scheduler") {
                return url
            }
        }
        if let last = matches.last, let swiftRange = Range(last.range, in: output) {
            return String(output[swiftRange])
        }
        return nil
    }

    public static func databaseID(named name: String, inListJSON json: String) -> String? {
        guard let data = json.data(using: .utf8),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return nil
        }
        for row in rows {
            guard let rowName = row["name"] as? String, rowName == name else { continue }
            if let uuid = row["uuid"] as? String, !uuid.isEmpty {
                return uuid
            }
        }
        return nil
    }

    public static func localWranglerConfig(existing: String?, example: String) -> String {
        if let existing, !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return existing
        }
        return example
    }

    public static func patchDatabaseID(in config: String, databaseID: String) -> String {
        let pattern = #""database_id"\s*:\s*"[^"]*""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return config }
        let range = NSRange(config.startIndex..<config.endIndex, in: config)
        guard let match = regex.firstMatch(in: config, range: range),
              let swiftRange = Range(match.range, in: config) else {
            return config
        }
        let current = String(config[swiftRange])
        let replacement = "\"database_id\": \"\(databaseID)\""
        if current == replacement {
            return config
        }
        return config.replacingCharacters(in: swiftRange, with: replacement)
    }

    public static func confirmedSecret(secret: String, confirmation: String) -> SecretConfirmation {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        let confirmed = confirmation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure("Enter a schedule server secret")
        }
        guard trimmed == confirmed else {
            return .failure("The secrets do not match")
        }
        return .success(trimmed)
    }

    public static let resetWarningTitle = "Reset the schedule server?"
    public static let resetWarningMessage = "This removes the saved schedule server address and secret from this Mac. No address or secret will remain saved. Schedules will stop until you set the schedule server up again."

    public static func overwriteWarning(configured: Bool, address: String, hasSecret: Bool) -> String? {
        let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard configured || !trimmedAddress.isEmpty || hasSecret else {
            return nil
        }
        return "A schedule server is already set up. Creating a new one will overwrite it."
    }

    public static func progressMessage(from line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard progressMessages.contains(trimmed) else { return nil }
        return trimmed
    }

    public static func isLoggedIn(whoamiJSON json: String) -> Bool {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let loggedIn = object["loggedIn"] as? Bool else {
            return false
        }
        return loggedIn
    }

    private static let progressMessages: Set<String> = [
        "Setting up Schedule server...",
        "Installing Worker tools...",
        "Checking Cloudflare login...",
        "Already signed in to Cloudflare.",
        "Finish signing in to Cloudflare in the browser, then continue.",
        "Checking the schedule database...",
        "Using the existing schedule database.",
        "Creating the schedule database...",
        "Applying the schedule database schema...",
        "Deploying the schedule server...",
        "Saving Worker secrets...",
        "Checking the schedule server...",
        "Schedule server created!",
    ]
}
