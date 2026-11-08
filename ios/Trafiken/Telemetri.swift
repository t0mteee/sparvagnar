import Foundation
import TelemetryDeck

/// Anonym statistik över hur appen används, via TelemetryDeck. App-id:t kommer
/// från Konfig/Lokal.xcconfig (TELEMETRYDECK_APP_ID). Utan det skickas inget.
/// Skicka aldrig något som pekar ut en person, som position eller sökord.
enum Telemetri {
    private static var igang = false

    static func starta() {
        let id = (Bundle.main.infoDictionary?["TelemetryDeckAppID"] as? String) ?? ""
        guard !id.isEmpty, !igang else { return }
        TelemetryDeck.initialize(config: .init(appID: id))
        igang = true
    }

    static func signal(_ namn: String, _ parametrar: [String: String] = [:]) {
        guard igang else { return }
        TelemetryDeck.signal(namn, parameters: parametrar)
    }
}
