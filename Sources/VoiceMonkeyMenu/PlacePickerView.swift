import AppKit
import SwiftUI
import VoiceMonkeyCore

struct PlacePickerView: View {
    @Binding var query: String
    @Binding var match: PlaceMatch?
    @Binding var timeZone: String
    var confirmTitle: String? = nil
    var floatingMatches: Bool = false
    var onConfirm: (() -> Void)? = nil
    var onCancel: (() -> Void)? = nil

    @State private var matches: [PlaceMatch] = []
    @State private var searchMessage: String?
    @State private var showMatches = false
    @State private var highlight = 0
    @State private var searchID = 0
    @StateObject private var locator = CurrentLocationService()
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DockLabel(text: "Place")
                .padding(.bottom, 6)
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        DockField {
                            TextField("Search for a place", text: $query)
                                .textFieldStyle(.plain)
                                .font(AppFonts.ui(.body))
                                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                                .onChange(of: query) { _, value in
                                    if match?.name != value {
                                        match = nil
                                    }
                                    Task { await search(value) }
                                }
                                .onAppear {
                                    showMatches = false
                                }
                                .onKeyPress(.upArrow) {
                                    moveHighlight(-1)
                                    return showMatches ? .handled : .ignored
                                }
                                .onKeyPress(.downArrow) {
                                    moveHighlight(1)
                                    return showMatches ? .handled : .ignored
                                }
                                .onKeyPress(.return) {
                                    chooseHighlighted()
                                    return showMatches && !matches.isEmpty ? .handled : .ignored
                                }
                        }
                        currentLocationButton
                    }
                    if showMatches && !floatingMatches {
                        matchList
                    }
                    Text("Choose a match from the list. Typed text alone is not a place.")
                        .font(AppFonts.ui(.caption))
                        .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                }
                if showMatches && floatingMatches {
                    matchList
                        .offset(y: 46)
                        .zIndex(4)
                }
            }
            .padding(.bottom, 18)

            DockLabel(text: "Timezone")
                .padding(.bottom, 6)
            DockDropdown(
                title: "Timezone",
                selection: $timeZone,
                options: timeZones.map { ($0, $0) },
                searchable: true,
                searchPlaceholder: "Search timezones"
            ) {
                Text(timeZone)
                    .font(AppFonts.ui(.body))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            }

            if let searchMessage {
                Text(searchMessage)
                    .font(AppFonts.ui(.caption))
                    .foregroundStyle(Theme.color("Error", scheme: scheme))
                    .padding(.top, 8)
            }
            if let locationMessage = locator.message {
                Text(locationMessage)
                    .font(AppFonts.ui(.caption))
                    .foregroundStyle(Theme.color("Error", scheme: scheme))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            if locator.needsSettings {
                DockGhostButton(title: "Open Location Settings") {
                    locator.openSettings()
                }
                .padding(.top, 8)
            }

            if confirmTitle != nil || onCancel != nil {
                HStack(spacing: 8) {
                    Spacer()
                    if let onCancel {
                        DockGhostButton(title: "Cancel", action: onCancel)
                    }
                    if let confirmTitle, let onConfirm {
                        DockPrimaryButton(title: confirmTitle, action: onConfirm)
                            .disabled(match == nil)
                    }
                }
                .padding(.top, 14)
            }
        }
    }

    private var currentLocationButton: some View {
        Button {
            Task { await useCurrentLocation() }
        } label: {
            PhosphorIcon(name: .mapPin, size: 18, color: Theme.color("Text Primary", scheme: scheme))
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.color("Surface", scheme: scheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
                )
                .dockHitTarget()
        }
        .buttonStyle(.plain)
        .dockPointer()
        .dockTip("Current location")
        .accessibilityLabel("Current location")
        .disabled(locator.isWorking)
    }

    private var matchList: some View {
        VStack(alignment: .leading, spacing: 0) {
            if matches.isEmpty {
                Text(searchMessage ?? "No matching places")
                    .font(AppFonts.ui(.caption))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                    .padding(12)
            } else {
                ForEach(Array(matches.enumerated()), id: \.offset) { index, item in
                    Button {
                        pick(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(AppFonts.ui(.body, weight: .semibold))
                                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                            if !item.region.isEmpty {
                                Text(item.region)
                                    .font(AppFonts.ui(.caption))
                                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            index == highlight || (match?.name == item.name && match?.latitude == item.latitude)
                                ? Theme.color("Surface Selected", scheme: scheme)
                                : Color.clear
                        )
                        .dockHitTarget()
                    }
                    .buttonStyle(.plain)
                    .dockPointer()
                    .overlay(alignment: .top) {
                        if index > 0 {
                            Rectangle()
                                .fill(Theme.color("Border", scheme: scheme))
                                .frame(height: 1)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(floatingMatches ? Color(hex: "#243140") : Theme.color("Surface", scheme: scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
        )
        .shadow(color: floatingMatches ? .black.opacity(0.4) : .clear, radius: 14, y: 8)
    }

    private var timeZones: [String] {
        var zones = TimeZone.knownTimeZoneIdentifiers
        if !zones.contains(timeZone) {
            zones.insert(timeZone, at: 0)
        }
        return zones
    }

    private func search(_ value: String) async {
        searchID += 1
        let currentSearch = searchID
        guard PlaceQuery.shouldSearch(query: value, selectedName: match?.name) else {
            matches = []
            showMatches = false
            searchMessage = nil
            highlight = 0
            return
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let found = try await PlaceLookup().searchMatches(name: trimmed)
            guard currentSearch == searchID else { return }
            guard PlaceQuery.shouldSearch(query: query, selectedName: match?.name) else {
                matches = []
                showMatches = false
                return
            }
            matches = found
            showMatches = true
            highlight = 0
            searchMessage = found.isEmpty ? "No matching places" : nil
        } catch {
            guard currentSearch == searchID else { return }
            matches = []
            showMatches = true
            highlight = 0
            searchMessage = "No matching places"
        }
    }

    private func pick(_ item: PlaceMatch) {
        match = item
        query = item.name
        timeZone = item.timeZone
        showMatches = false
        searchMessage = nil
    }

    private func moveHighlight(_ delta: Int) {
        guard showMatches, !matches.isEmpty else { return }
        highlight = min(max(highlight + delta, 0), matches.count - 1)
    }

    private func chooseHighlighted() {
        guard showMatches, matches.indices.contains(highlight) else { return }
        pick(matches[highlight])
    }

    private func useCurrentLocation() async {
        guard let found = await locator.requestPlace() else { return }
        pick(found)
        query = found.name
    }
}
