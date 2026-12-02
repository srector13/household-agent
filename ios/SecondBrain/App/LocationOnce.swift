import CoreLocation

/// Asks for the phone's location once (for the weather's "home"), with a place name for display.
@MainActor
final class LocationOnce: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Error>?

    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    /// The current location and a short place name ("Overland Park, KS").
    func fetch() async throws -> (CLLocation, String?) {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        switch manager.authorizationStatus {
        case .denied, .restricted:
            throw Failure(errorDescription: "Location is off for Second Brain. Turn it on in iOS Settings → Privacy → Location Services.")
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        default:
            break
        }
        let loc = try await withCheckedThrowingContinuation { (c: CheckedContinuation<CLLocation, Error>) in
            continuation = c
            manager.requestLocation()
        }
        var name: String?
        if let p = try? await CLGeocoder().reverseGeocodeLocation(loc).first {
            name = [p.locality, p.administrativeArea].compactMap { $0 }.joined(separator: ", ")
        }
        return (loc, name)
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        MainActor.assumeIsolated {
            continuation?.resume(returning: loc)
            continuation = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated {
            continuation?.resume(throwing: error)
            continuation = nil
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            if manager.authorizationStatus == .denied {
                continuation?.resume(throwing: Failure(errorDescription: "Location is off for Second Brain."))
                continuation = nil
            }
        }
    }
}
