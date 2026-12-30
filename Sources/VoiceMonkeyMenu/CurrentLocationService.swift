import AppKit
import CoreLocation
import Foundation
import VoiceMonkeyCore

@MainActor
final class CurrentLocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var message: String?
    @Published var isWorking = false
    @Published var needsSettings = false

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<PlaceMatch?, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func requestPlace() async -> PlaceMatch? {
        message = nil
        needsSettings = false
        switch manager.authorizationStatus {
        case .denied, .restricted:
            manager.requestWhenInUseAuthorization()
            showDenied()
            return nil
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        default:
            break
        }
        isWorking = true
        defer { isWorking = false }
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            manager.requestLocation()
        }
    }

    func openSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices",
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
                self.showDenied()
                self.finish(nil)
            } else if manager.authorizationStatus == .authorizedAlways {
                manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            await self.resolve(location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if self.manager.authorizationStatus == .denied || self.manager.authorizationStatus == .restricted {
                self.showDenied()
            }
            self.finish(nil)
        }
    }

    private func showDenied() {
        needsSettings = true
        message = "Location is off. Open System Settings, go to Privacy & Security, then Location Services, and turn on VM Alexa."
    }

    private func resolve(_ location: CLLocation) async {
        let geocoder = CLGeocoder()
        do {
            let marks = try await geocoder.reverseGeocodeLocation(location)
            let mark = marks.first
            let match = CurrentLocationPlace.stored(
                locality: mark?.locality ?? mark?.name,
                administrativeArea: mark?.administrativeArea,
                country: mark?.country,
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                timeZone: mark?.timeZone?.identifier ?? TimeZone.current.identifier
            )
            finish(match)
        } catch {
            finish(nil)
        }
    }

    private func finish(_ match: PlaceMatch?) {
        continuation?.resume(returning: match)
        continuation = nil
    }
}
