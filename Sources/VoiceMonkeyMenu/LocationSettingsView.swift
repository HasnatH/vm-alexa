import SwiftUI
import VoiceMonkeyCore

struct LocationSettingsView: View {
    @State private var query = ""
    @State private var match: PlaceMatch?
    @State private var timeZone = TimeZone.current.identifier
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Location")
                .font(AppFonts.ui(.screenTitle, weight: .bold))
                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            Text("Sunrise and Sunset use this place and timezone for every schedule on this Mac.")
                .font(AppFonts.ui(.sidebar))
                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                .padding(.top, 8)
                .padding(.bottom, 22)
            PlacePickerView(query: $query, match: $match, timeZone: $timeZone, floatingMatches: false)
                .frame(maxWidth: 560, alignment: .leading)
                .onChange(of: match) { _, newMatch in
                    if let newMatch { save(newMatch) }
                }
                .onChange(of: timeZone) { _, newZone in
                    var settings = LocationSettings()
                    guard settings.isSet else { return }
                    settings.timeZone = newZone
                }
            Spacer()
        }
        .padding(.horizontal, DockMetrics.settingsPaddingX)
        .padding(.vertical, DockMetrics.mainPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear(perform: restore)
    }

    private func restore() {
        let settings = LocationSettings()
        if settings.isSet {
            match = PlaceMatch(
                name: settings.placeName,
                latitude: settings.latitude ?? 0,
                longitude: settings.longitude ?? 0,
                timeZone: settings.timeZone,
                region: settings.region
            )
            timeZone = settings.timeZone
            query = settings.placeName
        }
    }

    private func save(_ match: PlaceMatch) {
        var settings = LocationSettings()
        settings.save(match: PlaceMatch(
            name: match.name,
            latitude: match.latitude,
            longitude: match.longitude,
            timeZone: timeZone,
            region: match.region
        ))
    }
}
