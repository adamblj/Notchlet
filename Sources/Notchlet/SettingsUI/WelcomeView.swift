import SwiftUI

/// Écran de bienvenue, au premier lancement. Chaque fonction qui demande une permission
/// s'active ici, avec la raison de la demande : macOS affiche alors sa fenêtre d'accord.
/// Tout reste modifiable plus tard dans les réglages.
struct WelcomeView: View {
    @ObservedObject var hud: HUDManager
    @ObservedObject var bluetooth: BluetoothManager
    @ObservedObject var calendar: CalendarManager
    @ObservedObject var weather: WeatherManager
    let onSettings: () -> Void
    let onDone: () -> Void

    @AppStorage(SettingsKey.volumeHUDEnabled) private var volumeHUD = false
    @AppStorage(SettingsKey.brightnessHUDEnabled) private var brightnessHUD = false
    @AppStorage(SettingsKey.bluetoothAlertsEnabled) private var bluetoothAlerts = false
    @AppStorage(SettingsKey.calendarEnabled) private var calendarEnabled = false
    @AppStorage(SettingsKey.weatherEnabled) private var weatherEnabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bienvenue dans Notchlet").font(.system(size: 20, weight: .bold))
                    Text("Survole l'encoche pour ouvrir l'île. La musique, la batterie et l'étagère marchent déjà, sans permission.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SettingsSectionTitle(title: "Fonctions qui demandent une permission")
            SettingsCard {
                feature(SettingsToggleRow(title: "HUD du volume et de la luminosité", isOn: hudBinding),
                        reason: "Accessibilité : pour reconnaître les touches de volume et de luminosité.")
                SettingsDivider()
                feature(SettingsToggleRow(title: "Connexion des AirPods et appareils Bluetooth", isOn: .requiringAccess(
                    $bluetoothAlerts, granted: bluetooth.authorization == .allowedAlways
                ) {
                    if bluetooth.authorization == .notDetermined { bluetooth.requestPermission() }
                }), reason: "Bluetooth : pour savoir quand un appareil se connecte, et son niveau de batterie.")
                SettingsDivider()
                feature(SettingsToggleRow(title: "Prochains événements", isOn: .requiringAccess(
                    $calendarEnabled, granted: calendar.isAuthorized, request: calendar.requestAccess
                )), reason: "Calendriers : pour afficher tes rendez-vous et le bouton « Rejoindre ».")
                SettingsDivider()
                feature(SettingsToggleRow(title: "Météo", isOn: .requiringAccess($weatherEnabled, granted: weather.isAuthorized)),
                        reason: "Localisation : ta position est arrondie à environ 1 km avant d'être envoyée à Open-Meteo.")
            }
            Text("Si tu refuses une demande, tu pourras l'accorder plus tard dans Réglages Système > Confidentialité et sécurité.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            HStack {
                Button("Plus de réglages…", action: onSettings)
                Spacer()
                Button("Commencer", action: onDone)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
    }

    /// Les deux HUD reposent sur la même permission : un seul interrupteur les règle.
    private var hudBinding: Binding<Bool> {
        .requiringAccess(Binding(get: { volumeHUD && brightnessHUD },
                                 set: { volumeHUD = $0; brightnessHUD = $0 }),
                         granted: hud.isTrusted, request: hud.requestPermission)
    }

    private func feature(_ row: SettingsToggleRow, reason: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            row
            Text(reason)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
                .padding(.top, -4)
        }
    }
}
