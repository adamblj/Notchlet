import AppKit
import CoreLocation
import os

/// Météo actuelle, avec les codes WMO utilisés par Open-Meteo.
struct WeatherReport: Equatable {
    let temperature: Double
    let code: Int
    /// Prévisions du jour : `nil` si Open-Meteo ne les donne pas.
    var low: Double?
    var high: Double?
    /// Risque de pluie maximal de la journée, en pourcentage.
    var rainChance: Int?

    var symbol: String {
        switch code {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    var label: String {
        switch code {
        case 0: return String(localized: "Ciel dégagé")
        case 1, 2: return String(localized: "Partiellement nuageux")
        case 45, 48: return String(localized: "Brouillard")
        case 51...57: return String(localized: "Bruine")
        case 61...67, 80...82: return String(localized: "Pluie")
        case 71...77, 85, 86: return String(localized: "Neige")
        case 95...99: return String(localized: "Orage")
        default: return String(localized: "Couvert")
        }
    }

    var temperatureText: String { "\(Int(temperature.rounded()))°" }

    /// « 4° / 12° », ou `nil` sans prévisions du jour.
    var rangeText: String? {
        guard let low, let high else { return nil }
        return "\(Int(low.rounded()))° / \(Int(high.rounded()))°"
    }

    /// Lit la réponse d'Open-Meteo. Une réponse invalide donne `nil`.
    static func parse(_ data: Data) -> WeatherReport? {
        struct Response: Decodable {
            struct Current: Decodable {
                let temperature_2m: Double
                let weather_code: Int
            }
            struct Daily: Decodable {
                let temperature_2m_min: [Double?]?
                let temperature_2m_max: [Double?]?
                let precipitation_probability_max: [Int?]?
            }
            let current: Current
            let daily: Daily?
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        let daily = response.daily
        return WeatherReport(temperature: response.current.temperature_2m, code: response.current.weather_code,
                             low: daily?.temperature_2m_min?.first ?? nil,
                             high: daily?.temperature_2m_max?.first ?? nil,
                             rainChance: daily?.precipitation_probability_max?.first ?? nil)
    }
}

enum WeatherAPI {
    /// La position est arrondie à 0,01° (environ 1 km) : assez pour la météo, sans envoyer
    /// l'adresse exacte à un service tiers.
    static func url(latitude: Double, longitude: Double) -> URL? {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "temperature_2m_min,temperature_2m_max,precipitation_probability_max"),
            URLQueryItem(name: "forecast_days", value: "1"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        return components?.url
    }
}

/// Météo locale, via CoreLocation et Open-Meteo.
///
/// Permission : Localisation, demandée quand on active la rubrique.
@MainActor
final class WeatherManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var report: WeatherReport?
    @Published private(set) var isDenied = false
    @Published private(set) var isAuthorized = false
    @Published private(set) var errorMessage: String?

    private let locationManager = CLLocationManager()
    private var timer: Timer?
    private var retryTimer: Timer?
    /// Nouvelles demandes de position faites depuis le dernier succès.
    private var retryCount = 0
    private var isRunning = false

    func start() {
        locationManager.delegate = self
        // Une précision grossière suffit, et ménage la batterie.
        locationManager.desiredAccuracy = kCLLocationAccuracyKilometer
        readAuthorization()
        NotificationCenter.default.addObserver(
            self, selector: #selector(applySettings), name: UserDefaults.didChangeNotification, object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(update), name: NSWorkspace.didWakeNotification, object: nil
        )
        applySettings()
    }

    /// Ouvre l'app Météo de macOS.
    func openWeatherApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.weather") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func openPermissionSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")
        else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func applySettings() {
        let enabled = UserDefaults.standard.bool(forKey: SettingsKey.weatherEnabled)
        guard enabled != isRunning else { return }
        isRunning = enabled
        timer?.invalidate()
        retryTimer?.invalidate()
        retryCount = 0
        guard enabled else {
            locationManager.stopUpdatingLocation()
            report = nil
            errorMessage = nil
            return
        }
        // Le temps change lentement : une lecture par demi-heure suffit.
        let timer = Timer(timeInterval: 1800, target: self, selector: #selector(update), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        update()
    }

    @objc private func update() {
        readAuthorization()
        guard isRunning else { return }
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            break
        default:
            // `requestLocation()` abandonne au bout de quelques secondes, souvent trop peu pour un Mac,
            // qui se repère aux réseaux Wi-Fi. Ici, CoreLocation cherche jusqu'à trouver, et on
            // arrête dès la première position reçue.
            locationManager.startUpdatingLocation()
        }
    }

    /// État de l'autorisation de localisation, lu même quand la météo est désactivée, pour les réglages.
    private func readAuthorization() {
        let status = locationManager.authorizationStatus
        let authorized = status == .authorizedAlways
        if authorized != isAuthorized { isAuthorized = authorized }
        let denied = status == .denied || status == .restricted
        if denied != isDenied { isDenied = denied }
    }

    // CoreLocation appelle ces méthodes sur le thread qui a créé le gestionnaire, ici le principal.

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.update() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        manager.stopUpdatingLocation()
        let latitude = coordinate.latitude, longitude = coordinate.longitude
        Task { @MainActor in
            self.retryCount = 0
            await self.fetch(latitude: latitude, longitude: longitude)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let code = (error as? CLError)?.code
        // Visible dans Console (sous-système com.samikrim.Notchlet) : dit pourquoi la position manque.
        Logger(subsystem: "com.samikrim.Notchlet", category: "weather")
            .error("Échec de localisation, code CLError \((error as NSError).code, privacy: .public)")
        // Position pas encore trouvée : CoreLocation continue de chercher, ce n'est pas un échec.
        guard code != .locationUnknown else { return }
        manager.stopUpdatingLocation()
        let denied = code == .denied
        Task { @MainActor in
            self.errorMessage = String(localized: "Position indisponible pour le moment.")
            if !denied { self.scheduleRetry() }
        }
    }

    /// Un échec est souvent passager (réveil de veille, réseaux Wi-Fi mal connus) : on redemande
    /// la position une minute plus tard, trois fois au plus, puis on attend la lecture suivante.
    private func scheduleRetry() {
        guard isRunning, retryCount < Self.maxRetries else { return }
        retryCount += 1
        retryTimer?.invalidate()
        let timer = Timer(timeInterval: 60, target: self, selector: #selector(update), userInfo: nil, repeats: false)
        RunLoop.main.add(timer, forMode: .common)
        retryTimer = timer
    }

    static let maxRetries = 3

    private func fetch(latitude: Double, longitude: Double) async {
        guard let url = WeatherAPI.url(latitude: latitude, longitude: longitude) else { return }
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let new = WeatherReport.parse(data)
        else {
            // On garde la dernière météo connue plutôt que de vider l'affichage.
            errorMessage = String(localized: "Météo indisponible pour le moment.")
            return
        }
        guard isRunning else { return }
        report = new
        errorMessage = nil
    }
}
