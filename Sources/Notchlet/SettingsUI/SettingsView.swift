import SwiftUI

/// Une rubrique de la barre latérale. Une rubrique s'ajoute avec la fonctionnalité qu'elle règle.
enum SettingsPage: String, CaseIterable, Identifiable {
    case general, battery, devices, calls, focus, brightness, volume, nowPlaying, calendar, weather, timer, shelf, widgets, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return String(localized: "Général")
        case .battery: return String(localized: "Batterie")
        case .devices: return String(localized: "Appareils")
        case .brightness: return String(localized: "Luminosité")
        case .volume: return String(localized: "Volume")
        case .nowPlaying: return String(localized: "Lecture en cours")
        case .calendar: return String(localized: "Calendrier")
        case .weather: return String(localized: "Météo")
        case .shelf: return String(localized: "Étagère")
        case .timer: return String(localized: "Minuteur")
        case .widgets: return String(localized: "Widgets")
        case .calls: return String(localized: "Appels")
        case .focus: return String(localized: "Concentration")
        case .about: return String(localized: "À propos")
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .battery: return "bolt.fill"
        case .devices: return "headphones"
        case .brightness: return "sun.max.fill"
        case .volume: return "speaker.wave.2.fill"
        case .nowPlaying: return "play.fill"
        case .calendar: return "calendar"
        case .weather: return "cloud.sun.fill"
        case .shelf: return "tray.full.fill"
        case .timer: return "timer"
        case .widgets: return "square.grid.2x2.fill"
        case .calls: return "phone.fill"
        case .focus: return "moon.fill"
        case .about: return "info"
        }
    }

    var colors: [Color] {
        switch self {
        case .general: return [Color(white: 0.55), Color(white: 0.38)]
        case .battery: return [Color(red: 0.42, green: 0.85, blue: 0.45), Color(red: 0.20, green: 0.66, blue: 0.32)]
        case .devices: return [Color(red: 0.36, green: 0.68, blue: 0.98), Color(red: 0.18, green: 0.45, blue: 0.90)]
        case .brightness: return [Color(red: 1.00, green: 0.80, blue: 0.30), Color(red: 0.96, green: 0.60, blue: 0.14)]
        case .volume: return [Color(red: 0.62, green: 0.52, blue: 0.98), Color(red: 0.42, green: 0.30, blue: 0.88)]
        case .nowPlaying: return [Color(red: 1.00, green: 0.45, blue: 0.45), Color(red: 0.88, green: 0.22, blue: 0.32)]
        case .calendar: return [Color(red: 0.32, green: 0.80, blue: 0.82), Color(red: 0.12, green: 0.58, blue: 0.66)]
        case .weather: return [Color(red: 0.45, green: 0.75, blue: 1.00), Color(red: 0.22, green: 0.52, blue: 0.92)]
        case .shelf: return [Color(red: 0.86, green: 0.66, blue: 0.42), Color(red: 0.68, green: 0.46, blue: 0.24)]
        case .calls: return [Color(red: 0.40, green: 0.85, blue: 0.50), Color(red: 0.16, green: 0.62, blue: 0.30)]
        case .timer: return [Color(red: 1.00, green: 0.62, blue: 0.30), Color(red: 0.92, green: 0.40, blue: 0.16)]
        case .widgets: return [Color(red: 0.36, green: 0.56, blue: 0.98), Color(red: 0.20, green: 0.34, blue: 0.86)]
        case .focus: return [Color(red: 0.48, green: 0.45, blue: 0.95), Color(red: 0.30, green: 0.26, blue: 0.78)]
        case .about: return [Color(white: 0.55), Color(white: 0.38)]
        }
    }

    /// Groupes de la barre latérale, avec leur titre éventuel.
    static let groups: [(title: String?, pages: [SettingsPage])] = [
        (nil, [.general]),
        (String(localized: "Notifications"), [.battery, .devices, .calls, .focus, .brightness, .volume]),
        (String(localized: "Activités"), [.nowPlaying, .calendar, .weather, .timer, .shelf, .widgets]),
        ("Notchlet", [.about]),
    ]
}

struct SettingsView: View {
    let hud: HUDManager
    let bluetooth: BluetoothManager
    let calendar: CalendarManager
    let weather: WeatherManager
    let focus: FocusManager
    let updates: UpdateManager
    @State var page: SettingsPage = .general

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1)
            detail
        }
        .frame(width: 760, height: 580)
        .background(Color(white: 0.13))
        .foregroundStyle(.white)
        .font(.system(size: 13))
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }

    // Toutes les rubriques doivent tenir dans les 580 points de la fenêtre : si la colonne
    // déborde, SwiftUI la centre et la première rubrique remonte sous les boutons de fenêtre.
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(SettingsPage.groups, id: \.pages) { group in
                if let title = group.title {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                        .padding(.leading, 10)
                        .padding(.top, 12)
                        .padding(.bottom, 4)
                }
                ForEach(group.pages) { item in
                    Button {
                        page = item
                    } label: {
                        HStack(spacing: 10) {
                            SettingsIcon(symbol: item.symbol, colors: item.colors, size: 22)
                            Text(item.title)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.white.opacity(page == item ? 0.1 : 0))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.top, 44)
        .frame(width: 210)
        .background(Color(white: 0.10))
    }

    private var detail: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                SettingsIcon(symbol: page.symbol, colors: page.colors, size: 24)
                Text(page.title).font(.system(size: 15, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 20)
            .frame(height: 52)

            ScrollView {
                VStack(spacing: 12) {
                    switch page {
                    case .general: GeneralPage()
                    case .battery: BatteryPage()
                    case .devices: DevicesPage(bluetooth: bluetooth)
                    case .brightness: BrightnessPage(hud: hud)
                    case .volume: VolumePage(hud: hud)
                    case .nowPlaying: NowPlayingPage()
                    case .calendar: CalendarPage(calendar: calendar)
                    case .weather: WeatherPage(weather: weather)
                    case .shelf: ShelfPage()
                    case .calls: CallsPage(hud: hud)
                    case .focus: FocusPage(focus: focus)
                    case .timer: TimerPage()
                    case .widgets: WidgetsPage()
                    case .about: AboutPage(updates: updates)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private func seconds(_ value: Double) -> String { String(format: "%.1f s", value) }

// MARK: - Général

private struct GeneralPage: View {
    @AppStorage(SettingsKey.idleActivity) private var idleActivity = IdleActivity.music
    @AppStorage(SettingsKey.transparentWhenClosed) private var transparentWhenClosed = false
    @AppStorage(SettingsKey.duoEnabled) private var duoEnabled = true
    @AppStorage(SettingsKey.islandStyle) private var islandStyle = IslandStyle.black
    @AppStorage(SettingsKey.glassShade) private var glassShade = 0.25
    @AppStorage(SettingsKey.islandColor) private var islandColorHex = IslandColor.defaultHex
    @AppStorage(SettingsKey.islandColorFollowsArtwork) private var colorFollowsArtwork = false
    @AppStorage(SettingsKey.accentColor) private var accentHex = NotchletStyle.defaultAccentHex
    @AppStorage(SettingsKey.expandOnHover) private var expandOnHover = true
    @AppStorage(SettingsKey.hoverDelay) private var hoverDelay = 0.2
    @AppStorage(SettingsKey.islandShortcut) private var islandShortcut = IslandShortcut.none.rawValue
    @AppStorage(SettingsKey.pageShortcutsEnabled) private var pageShortcutsEnabled = false
    @AppStorage(SettingsKey.hapticFeedback) private var hapticFeedback = true
    @AppStorage(SettingsKey.naturalMovement) private var naturalMovement = false
    @AppStorage(SettingsKey.swipeToOpen) private var swipeToOpen = true
    @AppStorage(SettingsKey.swipeToSkip) private var swipeToSkip = true
    @AppStorage(SettingsKey.notchWidthOffset) private var notchWidth = 0.0
    @AppStorage(SettingsKey.notchHeightOffset) private var notchHeight = 0.0
    @AppStorage(SettingsKey.activeWidthOffset) private var activeWidth = 0.0
    @AppStorage(SettingsKey.activeHeightOffset) private var activeHeight = 0.0
    @AppStorage(SettingsKey.openWidthOffset) private var openWidth = 0.0
    @AppStorage(SettingsKey.openHeightOffset) private var openHeight = 0.0
    @AppStorage(SettingsKey.displayID) private var displayID = 0
    @AppStorage(SettingsKey.hideInFullscreen) private var hideInFullscreen = true
    @AppStorage(SettingsKey.showInDock) private var showInDock = true
    @AppStorage(SettingsKey.menuBarSymbol) private var menuBarSymbol = MenuBarSymbol.capsule
    @AppStorage(SettingsKey.menuBarText) private var menuBarText = ""
    @StateObject private var launchAtLogin = LaunchAtLoginManager()

    var body: some View {
        SettingsSectionTitle(title: "Démarrage")
        SettingsCard {
            SettingsToggleRow(title: "Lancer à l'ouverture de session", isOn: Binding(
                get: { launchAtLogin.isEnabled },
                set: { launchAtLogin.setEnabled($0) }
            ))
            SettingsDivider()
            SettingsToggleRow(title: "Afficher dans le Dock", isOn: $showInDock)
            if launchAtLogin.needsApproval {
                SettingsDivider()
                HStack {
                    Text("macOS attend ton accord.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Ouvrir Réglages Système") { launchAtLogin.openSystemSettings() }
                }
                .padding(14)
            }
            if let error = launchAtLogin.errorMessage {
                SettingsDivider()
                Text(error).foregroundStyle(.red).padding(14)
            }
        }

        Text("Sans l'icône du Dock, Notchlet reste joignable par son icône dans la barre des menus.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Icône de la barre des menus")
        SettingsCard {
            SettingsTilePicker(options: MenuBarSymbol.allCases, selection: $menuBarSymbol, label: \.label) { option in
                Image(systemName: option.rawValue).font(.system(size: 18, weight: .semibold))
            }
            .opacity(menuBarText.isEmpty ? 1 : 0.4)
            SettingsDivider()
            HStack {
                Text("Texte ou emoji")
                Spacer()
                TextField("Aucun", text: $menuBarText)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 140)
                    .onChange(of: menuBarText) { text in
                        if text.count > 12 { menuBarText = String(text.prefix(12)) }
                    }
            }
            .padding(14)
        }
        Text("Un texte ou un emoji remplace le symbole. Laisse le champ vide pour revenir au symbole.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Au repos")
        SettingsCard {
            SettingsTilePicker(options: IdleActivity.allCases, selection: $idleActivity, label: \.label) { option in
                Image(systemName: option.symbol).font(.system(size: 18, weight: .semibold))
            }
            SettingsDivider()
            SettingsToggleRow(title: "Fond transparent au repos", isOn: $transparentWhenClosed)
            SettingsDivider()
            SettingsToggleRow(title: "Mode Duo", isOn: $duoEnabled)
        }
        Text("Fond transparent : sans le curseur dessus, seuls la pochette, l'égaliseur ou le HUD restent visibles autour de l'encoche. Mode Duo : quand deux activités tournent en même temps (musique, minuteur, appel), elles se partagent l'île fermée, une de chaque côté de l'encoche.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Apparence de l'île ouverte")
        SettingsCard {
            SettingsTilePicker(options: IslandStyle.allCases, selection: $islandStyle, label: \.label) { option in
                IslandStylePreview(style: option, color: IslandColor.color(hex: islandColorHex))
            }
            if islandStyle.usesColor {
                SettingsDivider()
                HStack {
                    Text("Couleur")
                    Spacer()
                    ColorPicker("Couleur", selection: Binding(
                        get: { IslandColor.color(hex: islandColorHex) },
                        set: { islandColorHex = IslandColor.hex($0) }
                    ), supportsOpacity: false)
                    .labelsHidden()
                    .disabled(colorFollowsArtwork)
                }
                .padding(14)
                SettingsDivider()
                SettingsToggleRow(title: "Prendre la couleur de la pochette", isOn: $colorFollowsArtwork)
            }
            if islandStyle == .glass {
                SettingsDivider()
                SettingsSliderRow(title: "Opacité du verre", value: $glassShade, range: 0...0.8, step: 0.05,
                                  format: { String(format: "%.0f %%", $0 * 100) })
            }
        }
        Text("Le haut de l'île reste noir autour de l'encoche. « Verre » laisse deviner ce qu'il y a derrière l'île : sous macOS 26 et plus, le fond et les boutons passent en Liquid Glass, et l'opacité règle le voile sombre qui garde le texte lisible ; « Multicolore » fait tourner un arc-en-ciel sur le bord, fixe si « Réduire les animations » est activé dans Réglages Système > Accessibilité.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Couleur d'accent")
        SettingsCard {
            SettingsTilePicker(options: AccentPreset.allCases, selection: Binding(
                get: { AccentPreset.matching(accentHex) },
                // « Autre » garde la couleur actuelle : on la choisit avec le nuancier en dessous.
                set: { if $0 != .custom { accentHex = $0.rawValue } }
            ), label: \.label) { option in
                Circle()
                    .fill(IslandColor.color(hex: option == .custom ? accentHex : option.rawValue))
                    .frame(width: 18, height: 18)
            }
            SettingsDivider()
            HStack {
                Text("Couleur personnalisée")
                Spacer()
                ColorPicker("Couleur personnalisée", selection: Binding(
                    get: { IslandColor.color(hex: accentHex) },
                    set: { accentHex = IslandColor.hex($0) }
                ), supportsOpacity: false)
                .labelsHidden()
            }
            .padding(14)
        }
        Text("Boutons de l'île ouverte, curseurs, interrupteurs et contours prennent cette couleur.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Comportement")
        SettingsCard {
            // Le survol et le balayage sont les seuls moyens d'ouvrir l'île : on garde l'un des deux.
            SettingsToggleRow(title: "Ouvrir au survol", isOn: $expandOnHover)
                .disabled(expandOnHover && !swipeToOpen)
            if expandOnHover {
                SettingsDivider()
                SettingsSliderRow(title: "Délai de survol", value: $hoverDelay, range: 0...1, step: 0.1, format: seconds)
            }
            SettingsDivider()
            HStack {
                Text("Raccourci clavier")
                Spacer()
                Picker("Raccourci clavier", selection: $islandShortcut) {
                    ForEach(IslandShortcut.allCases) { Text($0.label).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            SettingsDivider()
            SettingsToggleRow(title: "Raccourcis des pages", isOn: $pageShortcutsEnabled)
            SettingsDivider()
            SettingsToggleRow(title: "Retour haptique", isOn: $hapticFeedback)
            SettingsDivider()
            SettingsToggleRow(title: "Masquer l'île en plein écran", isOn: $hideInFullscreen)
            SettingsDivider()
            HStack {
                Text("Écran")
                Spacer()
                Picker("Écran", selection: $displayID) {
                    Text("Automatique").tag(0)
                    ForEach(NSScreen.screens, id: \.displayID) { screen in
                        Text(screen.localizedName).tag(screen.displayID)
                    }
                    if displayID != 0, !NSScreen.screens.contains(where: { $0.displayID == displayID }) {
                        Text("Écran débranché").tag(displayID)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
        }
        Text("Raccourcis des pages : ⌃⌥E ouvre l'étagère, ⌃⌥V le presse-papiers (s'il fait partie des boutons de l'île) et ⌃⌥T le minuteur. Le même raccourci referme l'île. Aucune permission n'est demandée.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Boutons de l'île ouverte")
        PageButtonsCard()

        SettingsSectionTitle(title: "Gestes au trackpad")
        SettingsCard {
            SettingsToggleRow(title: "Mouvement inversé", isOn: $naturalMovement)
            SettingsDivider()
            SettingsToggleRow(title: "Balayer pour ouvrir ou fermer", isOn: $swipeToOpen)
                .disabled(swipeToOpen && !expandOnHover)
            SettingsDivider()
            SettingsToggleRow(title: "Balayer pour changer de morceau", isOn: $swipeToSkip)
        }

        // Les curseurs règlent un écart à la taille par défaut, mais affichent la taille réelle.
        let notch = NotchGeometry.detected(on: NotchGeometry.targetScreen()).notchSize
        let idle = CGSize(width: notch.width + notchWidth, height: notch.height + notchHeight)
        SettingsSectionTitle(title: "Taille de l'encoche au repos")
        sizeCard(.idle, base: notch, width: $notchWidth, height: $notchHeight)

        SettingsSectionTitle(title: "Taille avec la musique")
        // La musique ajoute une aile de 34 points de chaque côté de l'encoche.
        sizeCard(.active, base: CGSize(width: idle.width + 68, height: idle.height),
                 width: $activeWidth, height: $activeHeight)

        SettingsSectionTitle(title: "Taille de l'île ouverte")
        sizeCard(.open, base: CGSize(width: 345, height: 174), width: $openWidth, height: $openHeight)
        Text("Au milieu du curseur, l'île garde sa taille par défaut. Le réglage avec la musique s'applique aussi au HUD et aux alertes, qui ont chacun leur propre largeur. Tu peux aussi régler à la souris : maintiens ⌥ (Option) et fais glisser un bord de l'île, sur les côtés pour la largeur, vers le bas ou le haut pour la hauteur. Le réglage modifié dépend de l'état de l'île à ce moment-là.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Batterie

private struct BatteryPage: View {
    @AppStorage(SettingsKey.chargeAlertEnabled) private var chargeAlert = true
    @AppStorage(SettingsKey.lowBatteryAlertEnabled) private var lowAlert = true
    @AppStorage(SettingsKey.lowBatteryThreshold) private var threshold = 20
    @AppStorage(SettingsKey.lowBatterySoundEnabled) private var sound = true
    @AppStorage(SettingsKey.batteryAlertDuration) private var duration = 3.0
    @AppStorage(SettingsKey.batteryHidesPercentage) private var hidesPercentage = false

    var body: some View {
        SettingsCard {
            SettingsToggleRow(title: "Alerter au branchement du chargeur", isOn: $chargeAlert)
            SettingsDivider()
            SettingsSliderRow(title: "Durée d'affichage", value: $duration, range: 1...10, step: 0.5, format: seconds)
            SettingsDivider()
            SettingsToggleRow(title: "Alerter quand la batterie est faible", isOn: $lowAlert)
            if lowAlert {
                SettingsDivider()
                SettingsSliderRow(
                    title: "Seuil de batterie faible",
                    // `Slider` travaille avec des décimaux, le réglage est un entier.
                    value: Binding(get: { Double(threshold) }, set: { threshold = Int($0) }),
                    range: 5...50, step: 5
                ) { String(format: "%.0f %%", $0) }
                SettingsDivider()
                SettingsToggleRow(title: "Jouer un son", isOn: $sound)
            }
            SettingsDivider()
            SettingsToggleRow(title: "Masquer le pourcentage", isOn: $hidesPercentage)
        }
    }
}

// MARK: - Appareils

private struct DevicesPage: View {
    @ObservedObject var bluetooth: BluetoothManager
    @AppStorage(SettingsKey.bluetoothAlertsEnabled) private var isEnabled = false
    @AppStorage(SettingsKey.bluetoothAlertDuration) private var duration = 4.0

    var body: some View {
        SettingsCard {
            SettingsToggleRow(title: "Signaler la connexion des appareils", isOn: .requiringAccess(
                $isEnabled, granted: bluetooth.authorization == .allowedAlways
            ) {
                if bluetooth.authorization == .notDetermined { bluetooth.requestPermission() }
            })
            if isEnabled && (bluetooth.authorization == .denied || bluetooth.authorization == .restricted) {
                SettingsDivider()
                PermissionRow(
                    message: "Autorise Notchlet dans Réglages Système > Confidentialité et sécurité > Bluetooth.",
                    action: bluetooth.openPermissionSettings
                )
            }
            SettingsDivider()
            SettingsSliderRow(title: "Durée d'affichage", value: $duration, range: 1...10, step: 0.5, format: seconds)
        }
        Text("Pour des écouteurs, l'île affiche le niveau le plus faible des deux.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PermissionRow: View {
    let message: LocalizedStringKey
    let action: () -> Void

    /// macOS 27 a renommé la page Accessibilité.
    static var accessibilityMessage: LocalizedStringKey {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
            ? "Autorise Notchlet dans Réglages Système > Confidentialité et sécurité > Ignorer les protections du système et des apps, avec « Ignorer les protections système »."
            : "Autorise Notchlet dans Réglages Système > Confidentialité et sécurité > Accessibilité."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message).foregroundStyle(.secondary)
            Button("Ouvrir Réglages Système", action: action)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }
}

// MARK: - Luminosité et volume

/// Réglages communs aux deux HUD.
private struct HUDAppearanceRows: View {
    @Binding var style: HUDBarStyle
    @Binding var speed: HUDAnimationSpeed
    @Binding var showsPercentage: Bool

    var body: some View {
        SettingsTilePicker(options: HUDBarStyle.allCases, selection: $style, label: \.label) { option in
            switch option {
            case .white: BarPreview(colors: [.white, .white])
            case .accent: BarPreview(colors: [NotchletStyle.accent, NotchletStyle.accent])
            case .glow: BarPreview(colors: [.white, .white], glow: true)
            }
        }
        SettingsDivider()
        SettingsToggleRow(title: "Afficher le pourcentage", isOn: $showsPercentage)
        SettingsDivider()
        SettingsTilePicker(options: HUDAnimationSpeed.allCases, selection: $speed, label: \.label) { option in
            Image(systemName: option.symbol).font(.system(size: 16, weight: .semibold))
        }
    }
}

private struct BrightnessPage: View {
    @ObservedObject var hud: HUDManager
    @AppStorage(SettingsKey.brightnessHUDEnabled) private var isEnabled = false
    @AppStorage(SettingsKey.brightnessHUDDuration) private var duration = 1.5
    @AppStorage(SettingsKey.brightnessBarStyle) private var style = HUDBarStyle.white
    @AppStorage(SettingsKey.brightnessAnimationSpeed) private var speed = HUDAnimationSpeed.fast
    @AppStorage(SettingsKey.brightnessShowsPercentage) private var showsPercentage = false

    var body: some View {
        SettingsCard {
            SettingsToggleRow(title: "Remplacer le HUD de luminosité",
                              isOn: .requiringAccess($isEnabled, granted: hud.isTrusted, request: hud.requestPermission))
            if isEnabled && !hud.isTrusted {
                SettingsDivider()
                PermissionRow(
                    message: PermissionRow.accessibilityMessage,
                    action: hud.openPermissionSettings
                )
            }
            SettingsDivider()
            SettingsSliderRow(title: "Durée d'affichage", value: $duration, range: 0.5...5, step: 0.5, format: seconds)
            SettingsDivider()
            HUDAppearanceRows(style: $style, speed: $speed, showsPercentage: $showsPercentage)
        }
        Text("La luminosité repose sur une API privée d'Apple. Si elle cesse de fonctionner, macOS reprend la main sur ces touches.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct VolumePage: View {
    @ObservedObject var hud: HUDManager
    @AppStorage(SettingsKey.volumeHUDEnabled) private var isEnabled = false
    @AppStorage(SettingsKey.volumeHUDDuration) private var duration = 1.5
    @AppStorage(SettingsKey.volumeBarStyle) private var style = HUDBarStyle.white
    @AppStorage(SettingsKey.volumeAnimationSpeed) private var speed = HUDAnimationSpeed.fast
    @AppStorage(SettingsKey.volumeShowsPercentage) private var showsPercentage = false
    @AppStorage(SettingsKey.hudShowsOutputDevice) private var showsDevice = true

    var body: some View {
        SettingsCard {
            SettingsToggleRow(title: "Remplacer le HUD de volume",
                              isOn: .requiringAccess($isEnabled, granted: hud.isTrusted, request: hud.requestPermission))
            if isEnabled && !hud.isTrusted {
                SettingsDivider()
                PermissionRow(
                    message: PermissionRow.accessibilityMessage,
                    action: hud.openPermissionSettings
                )
            }
            SettingsDivider()
            SettingsSliderRow(title: "Durée d'affichage", value: $duration, range: 0.5...5, step: 0.5, format: seconds)
            SettingsDivider()
            HUDAppearanceRows(style: $style, speed: $speed, showsPercentage: $showsPercentage)
            SettingsDivider()
            SettingsToggleRow(title: "Afficher la sortie audio", isOn: $showsDevice)
        }
    }
}

// MARK: - Lecture en cours

private struct NowPlayingPage: View {
    @AppStorage(SettingsKey.musicColorStyle) private var style = MusicColorStyle.artwork
    @AppStorage(SettingsKey.musicSideButton) private var sideButton = MusicSideButton.shuffle
    @AppStorage(SettingsKey.quickPeekEnabled) private var quickPeek = true
    @AppStorage(SettingsKey.quickPeekDuration) private var peekDuration = 2.0
    @AppStorage(SettingsKey.liveWaveformEnabled) private var liveWaveform = false
    @AppStorage(SettingsKey.browserVideoEnabled) private var browserVideo = false
    @AppStorage(SettingsKey.lyricsEnabled) private var lyrics = false
    @AppStorage(SettingsKey.lyricsOffset) private var lyricsOffset = 0.0
    @AppStorage(SettingsKey.musicAnimatedBackground) private var animatedBackground = true

    var body: some View {
        SettingsSectionTitle(title: "Paroles")
        SettingsCard {
            SettingsToggleRow(title: "Afficher les paroles synchronisées", isOn: $lyrics)
            if lyrics {
                SettingsDivider()
                SettingsSliderRow(title: "Avance des paroles", value: $lyricsOffset, range: -2...2, step: 0.1,
                                  format: { String(format: "%+.1f s", $0) })
            }
        }
        Text("La ligne chantée remplace l'artiste, île ouverte. Les paroles viennent de LRCLIB (lrclib.net), une base libre : Notchlet lui envoie le titre et l'artiste de chaque morceau, rien d'autre. Aucune permission. Certains morceaux n'ont pas de paroles synchronisées. Si elles arrivent après le chant, augmente l'avance ; si elles arrivent trop tôt, diminue-la.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Vidéos du navigateur")
        SettingsCard {
            SettingsToggleRow(title: "Afficher les vidéos YouTube, Twitch…", isOn: $browserVideo)
        }
        Text("Chrome, Brave, Edge, Vivaldi et Safari. macOS demande d'autoriser Notchlet à contrôler le navigateur. Il faut aussi, une fois, autoriser le JavaScript : dans Chrome, menu Présentation > Développeur > Autoriser JavaScript à partir des événements Apple ; dans Safari, Réglages > Avancées > Afficher les fonctionnalités pour les développeurs, puis menu Développement > Autoriser JavaScript à partir des événements Apple. Les boutons ⏪ et ⏩ reculent ou avancent de 10 secondes.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Onde sonore")
        SettingsCard {
            SettingsToggleRow(title: "Suivre le son réel du Mac", isOn: $liveWaveform)
                .disabled(!AudioLevelManager.isSupported)
        }
        Text(AudioLevelManager.isSupported
             ? "macOS demande la permission de capturer l'audio, et signale la capture pendant la lecture. Seul le niveau du son est calculé : rien n'est enregistré ni envoyé. Si l'onde reste plate, autorise Notchlet dans Réglages Système > Confidentialité et sécurité."
             : "Nécessite macOS 14.2 ou plus récent. L'égaliseur animé reste affiché.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Style de couleur")
        SettingsCard {
            SettingsTilePicker(options: MusicColorStyle.allCases, selection: $style, label: \.label) { option in
                switch option {
                case .artwork: BarPreview(colors: [.orange, .purple])
                case .colored: BarPreview(colors: [NotchletStyle.accent, NotchletStyle.accent])
                case .gradient:
                    RoundedRectangle(cornerRadius: 6)
                        .fill(LinearGradient(colors: [.black, NotchletStyle.accent], startPoint: .top, endPoint: .bottom))
                        .frame(width: 56, height: 26)
                case .monochrome: BarPreview(colors: [Color(white: 0.7), Color(white: 0.7)])
                }
            }
            if style == .artwork {
                SettingsDivider()
                SettingsToggleRow(title: "Animer le fond pendant la lecture", isOn: $animatedBackground)
            }
        }

        SettingsSectionTitle(title: "Bouton à gauche des commandes")
        SettingsCard {
            SettingsTilePicker(options: MusicSideButton.allCases, selection: $sideButton, label: \.label) { option in
                Image(systemName: option.symbol).font(.system(size: 16, weight: .semibold))
            }
        }
        if sideButton == .favorite {
            Text("Favoris marque le morceau en favori dans Musique. Avec Spotify, Notchlet passe Spotify au premier plan un instant et simule son raccourci ⌥⇧B, qui ajoute le titre aux Titres likés, ou l'en retire s'il y est déjà. Cela demande la permission Accessibilité, et peut cesser de marcher si Spotify change ce raccourci.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        SettingsSectionTitle(title: "Aperçu rapide")
        SettingsCard {
            SettingsToggleRow(title: "Ouvrir l'île quand le morceau change", isOn: $quickPeek)
            if quickPeek {
                SettingsDivider()
                SettingsSliderRow(title: "Durée de l'aperçu", value: $peekDuration, range: 1...5, step: 0.5, format: seconds)
            }
        }
    }
}

/// Petite île dessinée dans chaque tuile du choix de style.
private struct IslandStylePreview: View {
    let style: IslandStyle
    let color: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ZStack {
            switch style {
            case .black, .neon, .rainbow: shape.fill(Color.black)
            case .solid: shape.fill(LinearGradient(colors: [.black, color], startPoint: .top, endPoint: .bottom))
            case .glass: shape.fill(Color.white.opacity(0.18))
            }
            if style == .neon {
                shape.stroke(color, lineWidth: 1.5).shadow(color: color, radius: 3)
            } else if style == .rainbow {
                shape.stroke(AngularGradient(colors: IslandStyle.rainbowColors, center: .center), lineWidth: 1.5)
            }
        }
        .frame(width: 48, height: 26)
    }
}

/// Choix des deux boutons de page : un troisième ne tiendrait pas à côté de l'encoche.
private struct PageButtonsCard: View {
    @AppStorage(SettingsKey.pageButtons) private var value = PageButtonKind.defaultValue

    var body: some View {
        let chosen = PageButtonKind.chosen(in: value)
        SettingsCard {
            ForEach(PageButtonKind.allCases) { kind in
                if kind != PageButtonKind.allCases.first { SettingsDivider() }
                SettingsToggleRow(title: title(kind), isOn: Binding(
                    get: { chosen.contains(kind) },
                    set: { isOn in
                        value = PageButtonKind.value(for: isOn ? chosen + [kind] : chosen.filter { $0 != kind })
                    }
                ))
                .disabled(!chosen.contains(kind) && chosen.count >= PageButtonKind.limit)
            }
        }
        Text("Deux boutons au plus : à côté de l'encoche, la place manque pour un troisième. Dans le calendrier, les autres pages s'affichent en dessous. Le bouton du calendrier n'apparaît que pendant la musique, quand un événement approche ; celui du presse-papiers, une fois activé dans la rubrique Étagère.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func title(_ kind: PageButtonKind) -> LocalizedStringKey {
        switch kind {
        case .calendar: return "Calendrier"
        case .timer: return "Minuteur"
        case .shelf: return "Étagère"
        case .clipboard: return "Presse-papiers"
        }
    }
}

/// `base` : taille par défaut, en points visibles. Le réglage enregistré reste un écart à cette taille.
@MainActor
private func sizeCard(_ mode: NotchResize.Mode, base: CGSize,
                      width: Binding<Double>, height: Binding<Double>) -> some View {
    SettingsCard {
        SettingsSliderRow(title: "Largeur", value: width, range: mode.widthRange, step: 1) {
            String(format: "%.0f pt", base.width + $0)
        }
        SettingsDivider()
        SettingsSliderRow(title: "Hauteur", value: height, range: mode.heightRange, step: 1) {
            String(format: "%.0f pt", base.height + $0)
        }
        if width.wrappedValue != 0 || height.wrappedValue != 0 {
            SettingsDivider()
            HStack {
                Text(String(format: String(localized: "Par défaut : %.0f × %.0f pt"), base.width, base.height))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Rétablir") {
                    width.wrappedValue = 0
                    height.wrappedValue = 0
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
        }
    }
}

// MARK: - Widgets

private struct WidgetsPage: View {
    @AppStorage(SettingsKey.widgetArtworkBackground) private var artworkBackground = true
    @AppStorage(SettingsKey.widgetLyrics) private var widgetLyrics = true
    @AppStorage(SettingsKey.lyricsEnabled) private var lyricsEnabled = false

    var body: some View {
        SettingsSectionTitle(title: "Lecture en cours")
        SettingsCard {
            SettingsToggleRow(title: "Pochette floutée en fond", isOn: $artworkBackground)
            SettingsDivider()
            SettingsToggleRow(title: "Afficher les paroles", isOn: $widgetLyrics)
                .disabled(!lyricsEnabled)
        }
        Text("Les paroles demandent aussi le réglage « Afficher les paroles synchronisées » de la rubrique Lecture en cours, et suivent son avance.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        Text("Les widgets « Lecture en cours », « Minuteur » et « Étagère » prennent la couleur d'accent de Notchlet (rubrique Général). Pour en ajouter un : clic droit sur le bureau, « Modifier les widgets », puis cherche Notchlet. macOS 14 ou plus récent.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Minuteur

private struct TimerPage: View {
    @AppStorage(SettingsKey.timerSoundEnabled) private var sound = true

    var body: some View {
        SettingsCard {
            SettingsToggleRow(title: "Son à la fin", isOn: $sound)
        }
        Text("Le bouton ⏲ de l'île ouverte affiche des durées toutes prêtes et une durée au choix. Pendant le décompte, le temps restant s'affiche dans l'île fermée, à côté de la musique en mode Duo. Pour afficher ce bouton, choisis-le dans Général > Boutons de l'île ouverte.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Calendrier

private struct CalendarPage: View {
    @ObservedObject var calendar: CalendarManager
    @AppStorage(SettingsKey.calendarEnabled) private var isEnabled = false
    @AppStorage(SettingsKey.calendarReminderEnabled) private var reminderEnabled = true
    @AppStorage(SettingsKey.calendarReminderLead) private var lead = 10.0
    @AppStorage(SettingsKey.calendarAlertDuration) private var duration = 5.0
    @AppStorage(SettingsKey.calendarSoundEnabled) private var sound = true
    @AppStorage(SettingsKey.hourlyChimeEnabled) private var hourlyChime = false

    var body: some View {
        SettingsCard {
            SettingsToggleRow(title: "Afficher les événements dans l'île",
                              isOn: .requiringAccess($isEnabled, granted: calendar.isAuthorized,
                                                     request: calendar.requestAccess))
            if isEnabled && calendar.isDenied {
                SettingsDivider()
                PermissionRow(
                    message: "Autorise Notchlet dans Réglages Système > Confidentialité et sécurité > Calendriers.",
                    action: calendar.openPermissionSettings
                )
            }
        }

        SettingsSectionTitle(title: "Rappels")
        SettingsCard {
            SettingsToggleRow(title: "Rappeler avant un événement", isOn: $reminderEnabled)
            if reminderEnabled {
                SettingsDivider()
                SettingsSliderRow(title: "Délai du rappel", value: $lead, range: 1...30, step: 1) {
                    String(format: "%.0f min", $0)
                }
                SettingsDivider()
                SettingsSliderRow(title: "Durée d'affichage", value: $duration, range: 1...10, step: 0.5, format: seconds)
                SettingsDivider()
                SettingsToggleRow(title: "Jouer un son", isOn: $sound)
            }
        }
        .disabled(!isEnabled)

        SettingsSectionTitle(title: "Carillon")
        SettingsCard {
            SettingsToggleRow(title: "Sonner à chaque heure", isOn: $hourlyChime)
        }

        if isEnabled && !calendar.calendars.isEmpty {
            SettingsSectionTitle(title: "Calendriers")
            SettingsCard {
                ForEach(Array(calendar.calendars.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { SettingsDivider() }
                    HStack(spacing: 10) {
                        Circle().fill(Color(cgColor: item.color)).frame(width: 10, height: 10)
                        SettingsToggleRow(verbatim: item.title, isOn: Binding(
                            get: { calendar.isVisible(item) },
                            set: { calendar.setVisible($0, calendar: item) }
                        ))
                        .padding(.horizontal, -14)
                    }
                    .padding(.horizontal, 14)
                }
            }
        }
    }
}

// MARK: - Météo

private struct WeatherPage: View {
    @ObservedObject var weather: WeatherManager
    @AppStorage(SettingsKey.weatherEnabled) private var isEnabled = false

    var body: some View {
        SettingsCard {
            // Activer la météo lance la demande de localisation (voir WeatherManager).
            SettingsToggleRow(title: "Afficher la météo dans l'île",
                              isOn: .requiringAccess($isEnabled, granted: weather.isAuthorized))
            if isEnabled && weather.isDenied {
                SettingsDivider()
                PermissionRow(
                    message: "Autorise Notchlet dans Réglages Système > Confidentialité et sécurité > Service de localisation.",
                    action: weather.openPermissionSettings
                )
            }
            if isEnabled, let report = weather.report {
                SettingsDivider()
                HStack {
                    Text(report.label)
                    Spacer()
                    WeatherBadge(report: report)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
            }
            if isEnabled, !weather.isDenied, let error = weather.errorMessage {
                SettingsDivider()
                Text(error)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
        }
        Text("Ta position, arrondie à environ 1 km, est envoyée au service gratuit Open-Meteo toutes les 30 minutes. La météo s'affiche dans l'île ouverte quand aucune musique ne joue.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Appels

private struct CallsPage: View {
    @ObservedObject var hud: HUDManager
    @AppStorage(SettingsKey.callIndicatorEnabled) private var indicator = true
    @AppStorage(SettingsKey.incomingCallsEnabled) private var incoming = false
    @AppStorage(SettingsKey.cameraAlertsEnabled) private var camera = true

    var body: some View {
        SettingsCard {
            SettingsToggleRow(title: "Signaler un appel en cours", isOn: $indicator)
        }
        Text("L'île s'allume quand une app utilise le micro depuis quelques secondes, avec la durée et un bouton pour couper le micro. L'app ne sait pas s'il s'agit vraiment d'un appel : une dictée ou un enregistrement l'activent aussi. Le son du micro n'est jamais écouté.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsCard {
            SettingsToggleRow(title: "Signaler la caméra", isOn: $camera)
        }
        Text("L'île s'allume quand une app allume ou éteint la caméra. Notchlet demande seulement à macOS si une caméra tourne : il ne voit jamais l'image.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsCard {
            SettingsToggleRow(title: "Afficher les appels entrants",
                              isOn: .requiringAccess($incoming, granted: hud.isTrusted, request: hud.requestPermission))
            if incoming && !hud.isTrusted {
                SettingsDivider()
                PermissionRow(
                    message: PermissionRow.accessibilityMessage,
                    action: hud.openPermissionSettings
                )
            }
        }
        Text("Fonction fragile : macOS ne donne pas accès aux appels. L'app lit les bannières de notification à l'écran chaque seconde, et ne retient que celles qui ont des boutons Accepter et Refuser. Une mise à jour de macOS peut la casser. Rien n'est enregistré.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Concentration

private struct FocusPage: View {
    @ObservedObject var focus: FocusManager
    @AppStorage(SettingsKey.focusEnabled) private var isEnabled = false

    var body: some View {
        SettingsCard {
            // L'Accès complet au disque ne se vérifie qu'en lisant : on se fie au dernier échec de lecture.
            SettingsToggleRow(title: "Signaler les modes de concentration",
                              isOn: .requiringAccess($isEnabled, granted: !focus.isDenied))
            if isEnabled && focus.isDenied {
                SettingsDivider()
                PermissionRow(
                    message: "Ajoute Notchlet dans Réglages Système > Confidentialité et sécurité > Accès complet au disque, puis relance l'app.",
                    action: focus.openPermissionSettings
                )
            }
            if isEnabled, let mode = focus.mode {
                SettingsDivider()
                HStack {
                    Text("Mode actif")
                    Spacer()
                    Text(mode.name).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
            }
        }
        Text("Fonction fragile : Apple ne fournit pas d'API pour connaître le mode actif. L'Accès complet au disque donne à Notchlet un accès à tous tes fichiers, même s'il ne lit que deux fichiers de réglages de macOS. Une concentration programmée peut ne pas être détectée, et une mise à jour de macOS peut casser cette fonction.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Étagère

private struct ShelfPage: View {
    @AppStorage(SettingsKey.shelfEnabled) private var isEnabled = true
    @AppStorage(SettingsKey.shelfScreenshots) private var screenshots = false
    @AppStorage(SettingsKey.downloadsEnabled) private var downloads = true
    @AppStorage(SettingsKey.clipboardEnabled) private var clipboard = false

    var body: some View {
        SettingsCard {
            SettingsToggleRow(title: "Activer l'étagère de fichiers", isOn: $isEnabled)
            SettingsDivider()
            SettingsToggleRow(title: "Ajouter les captures d'écran", isOn: $screenshots)
                .disabled(!isEnabled)
        }
        Text("Glisse un fichier vers l'encoche pour le déposer. Double-clique dessus pour l'ouvrir, ou fais-le glisser ailleurs. Clic droit : ouvrir, afficher dans le Finder, partager (AirDrop, Messages, Mail…) ou retirer. L'étagère garde de simples raccourcis jusqu'à la fermeture de l'app : tes fichiers ne sont ni copiés, ni déplacés, ni supprimés.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        Text("Captures d'écran : chaque nouvelle capture arrive sur l'étagère. macOS te demandera l'accès au dossier des captures (le Bureau par défaut).")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Presse-papiers")
        SettingsCard {
            SettingsToggleRow(title: "Garder les derniers textes copiés", isOn: $clipboard)
        }
        Text("Les cinq derniers textes copiés s'affichent dans la page Presse-papiers de l'île ; un clic en recopie un. Notchlet ignore ce qu'un gestionnaire de mots de passe marque comme secret et oublie la liste à la fermeture. Clic droit pour épingler un texte (trois au plus) : les textes épinglés sont gardés en clair dans les réglages de Notchlet, d'un lancement à l'autre.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsSectionTitle(title: "Téléchargements")
        SettingsCard {
            SettingsToggleRow(title: "Afficher les téléchargements en cours", isOn: $downloads)
        }
        Text("La progression des fichiers téléchargés par Safari ou Chrome dans le dossier Téléchargements s'affiche dans l'île fermée, puis le nom du fichier à la fin. Notchlet lit seulement la progression annoncée par le navigateur, pas le contenu des fichiers.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - À propos

private struct AboutPage: View {
    @ObservedObject var updates: UpdateManager
    @AppStorage(SettingsKey.updateCheckEnabled) private var checkAtLaunch = true
    private static let repository = "https://github.com/sami-krm/Notchlet"
    private static let website = "https://skrim.dev"

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    var body: some View {
        SettingsCard {
            HStack {
                Text("Version")
                Spacer()
                Text("v" + version)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            SettingsDivider()
            AboutLink(title: "Voir les versions publiées", address: Self.repository + "/releases")
        }

        SettingsSectionTitle(title: "Mises à jour")
        SettingsCard {
            HStack(spacing: 10) {
                updateStatus
                Spacer()
                if case .available(_, let page) = updates.status {
                    if updates.canInstall {
                        Button("Installer et relancer") { updates.install() }
                    } else {
                        Link("Télécharger", destination: page)
                    }
                } else if updates.status == .installing {
                    EmptyView()
                } else {
                    Button("Rechercher") { updates.check() }
                        .disabled(updates.status == .checking)
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            SettingsDivider()
            SettingsToggleRow(title: "Rechercher au lancement", isOn: $checkAtLaunch)
        }
        Text("Notchlet consulte la liste publique des versions sur GitHub, sans rien envoyer d'autre. « Installer et relancer » télécharge le zip de la version, vérifie son empreinte et sa signature, remplace l'app puis la relance. macOS peut ensuite redemander les permissions déjà accordées, comme l'Accessibilité. Si l'app ne peut pas se remplacer elle-même (dossier protégé, copie lancée depuis le zip), « Télécharger » ouvre la page de la version.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

        SettingsCard {
            SettingsDivider()
            AboutLink(title: "Signaler un problème ou proposer une idée", address: Self.repository + "/issues")
            SettingsDivider()
            AboutLink(title: "Lire le code source", address: Self.repository)
            SettingsDivider()
            AboutLink(title: "Site de l'auteur · skrim.dev", address: Self.website)
        }
    }
}

extension AboutPage {
    @ViewBuilder fileprivate var updateStatus: some View {
        switch updates.status {
        case .idle:
            Text("Pas encore vérifié").foregroundStyle(.secondary)
        case .checking:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Recherche…").foregroundStyle(.secondary)
            }
        case .upToDate:
            Label("Notchlet est à jour", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .available(let version, _):
            Label("Version \(version) disponible", systemImage: "arrow.down.circle.fill")
                .foregroundStyle(NotchletStyle.accent)
        case .installing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Installation…").foregroundStyle(.secondary)
            }
        case .installFailed:
            Label("Installation impossible, rien n'a été modifié", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        case .failed:
            Label("Impossible de joindre GitHub", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }
}

private struct AboutLink: View {
    let title: LocalizedStringKey
    let address: String

    var body: some View {
        if let url = URL(string: address) {
            Link(destination: url) {
                HStack {
                    Text(title)
                    Spacer()
                    Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
