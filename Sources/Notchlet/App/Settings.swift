/// Clés `@AppStorage` de l'app, regroupées ici pour éviter les fautes de frappe.
/// `@AppStorage` lit et écrit une valeur dans les préférences de l'app (`UserDefaults`).
enum SettingsKey {
    // Général
    static let expandOnHover = "expandOnHover"
    /// Temps de survol avant l'ouverture de l'île, en secondes.
    static let hoverDelay = "hoverDelay"
    static let hapticFeedback = "hapticFeedback"
    static let naturalMovement = "naturalMovement"
    static let swipeToOpen = "swipeToOpen"
    static let swipeToSkip = "swipeToSkip"
    /// Ajustement de la taille de l'encoche, en points.
    static let notchWidthOffset = "notchWidthOffset"
    static let notchHeightOffset = "notchHeightOffset"
    /// Ajustement supplémentaire quand une activité (musique, HUD…) élargit l'île fermée.
    static let activeWidthOffset = "activeWidthOffset"
    static let activeHeightOffset = "activeHeightOffset"
    /// Ajustement de l'île ouverte, à partir de sa taille par défaut (345 × 174 points).
    static let openWidthOffset = "openWidthOffset"
    static let openHeightOffset = "openHeightOffset"
    static let idleActivity = "idleActivity"
    /// Fond transparent quand l'île est fermée (sans le curseur dessus).
    static let transparentWhenClosed = "transparentWhenClosed"
    /// Mode Duo : deux activités de fond se partagent l'île fermée.
    static let duoEnabled = "duoEnabled"

    /// Boutons de page affichés à côté de l'encoche, île ouverte (voir `PageButtonKind`).
    static let pageButtons = "pageButtons"

    // Minuteur
    static let timerSoundEnabled = "timerSoundEnabled"

    // Mises à jour
    static let updateCheckEnabled = "updateCheckEnabled"

    // Fichiers
    /// Ajoute chaque nouvelle capture d'écran à l'étagère (accès au dossier des captures).
    static let shelfScreenshots = "shelfScreenshots"
    static let downloadsEnabled = "downloadsEnabled"
    /// Dernière version signalée dans l'île, pour ne pas la signaler à chaque lancement.
    static let updateNotifiedVersion = "updateNotifiedVersion"
    /// Apparence de l'île ouverte : style, couleur choisie ("#RRGGBB"), ou couleur de la pochette.
    static let islandStyle = "islandStyle"
    /// Opacité du voile sombre du style Verre, de 0 (verre clair) à 0,8.
    static let glassShade = "glassShade"
    static let islandColor = "islandColor"
    static let islandColorFollowsArtwork = "islandColorFollowsArtwork"
    /// Couleur d'accent des boutons et des réglages ("#RRGGBB"), ambre par défaut.
    static let accentColor = "accentColor"
    /// Identifiant de l'écran choisi ; 0 signifie « automatique ».
    static let displayID = "displayID"
    static let hideInFullscreen = "hideInFullscreen"

    // Lecture en cours
    static let musicColorStyle = "musicColorStyle"
    static let musicSideButton = "musicSideButton"
    static let quickPeekEnabled = "quickPeekEnabled"
    static let quickPeekDuration = "quickPeekDuration"
    /// Vidéos des navigateurs. Désactivé par défaut : l'activer déclenche la demande d'Automatisation.
    static let browserVideoEnabled = "browserVideoEnabled"
    /// Paroles synchronisées (LRCLIB). Désactivé par défaut : le titre et l'artiste quittent le Mac.
    static let lyricsEnabled = "lyricsEnabled"
    /// Avance des paroles en secondes : positive si elles arrivent en retard sur le chant.
    static let lyricsOffset = "lyricsOffset"
    /// Avec le style « Pochette », la pochette floutée bouge lentement derrière le lecteur.
    static let musicAnimatedBackground = "musicAnimatedBackground"
    /// Widget « Lecture en cours » : pochette floutée en fond, et ligne de paroles chantée.
    static let widgetArtworkBackground = "widgetArtworkBackground"
    static let widgetLyrics = "widgetLyrics"

    // Batterie
    static let chargeAlertEnabled = "chargeAlertEnabled"
    static let lowBatteryAlertEnabled = "lowBatteryAlertEnabled"
    /// Niveau de batterie, en pourcentage, qui déclenche l'alerte.
    static let lowBatteryThreshold = "lowBatteryThreshold"
    static let lowBatterySoundEnabled = "lowBatterySoundEnabled"
    static let batteryAlertDuration = "batteryAlertDuration"
    static let batteryHidesPercentage = "batteryHidesPercentage"

    // HUD. Désactivés par défaut : les activer déclenche la demande de permission Accessibilité.
    static let volumeHUDEnabled = "volumeHUDEnabled"
    static let brightnessHUDEnabled = "brightnessHUDEnabled"
    static let volumeHUDDuration = "volumeHUDDuration"
    static let brightnessHUDDuration = "brightnessHUDDuration"
    static let volumeBarStyle = "volumeBarStyle"
    static let brightnessBarStyle = "brightnessBarStyle"
    static let volumeAnimationSpeed = "volumeAnimationSpeed"
    static let brightnessAnimationSpeed = "brightnessAnimationSpeed"
    static let volumeShowsPercentage = "volumeShowsPercentage"
    static let brightnessShowsPercentage = "brightnessShowsPercentage"
    static let hudShowsOutputDevice = "hudShowsOutputDevice"

    // Appareils. Désactivé par défaut : l'activer déclenche la demande de permission Bluetooth.
    static let bluetoothAlertsEnabled = "bluetoothAlertsEnabled"
    static let bluetoothAlertDuration = "bluetoothAlertDuration"

    /// Écran de bienvenue déjà vu : il ne s'affiche qu'au premier lancement.
    static let welcomeShown = "welcomeShown"
    /// Icône de Notchlet dans le Dock. Sans elle, l'app reste joignable par la barre des menus.
    static let showInDock = "showInDock"
    /// Symbole de la barre des menus (voir `MenuBarSymbol`), remplacé par `menuBarText` s'il est rempli.
    static let menuBarSymbol = "menuBarSymbol"
    static let menuBarText = "menuBarText"
    static let islandShortcut = "islandShortcut"
    static let pageShortcutsEnabled = "pageShortcutsEnabled"
    /// Suivi du presse-papiers. Absent des valeurs par défaut : `ClipboardManager` reconnaît
    /// ainsi une installation qui avait déjà choisi le bouton Presse-papiers.
    static let clipboardEnabled = "clipboardEnabled"
    /// Textes épinglés du presse-papiers, gardés d'un lancement à l'autre.
    static let clipboardPinned = "clipboardPinned"
    /// Dernière version lancée : une version plus récente affiche ses nouveautés une fois.
    static let lastLaunchedVersion = "lastLaunchedVersion"

    // Calendrier. Désactivé par défaut : l'activer déclenche la demande de permission Calendrier.
    static let calendarEnabled = "calendarEnabled"
    static let calendarReminderEnabled = "calendarReminderEnabled"
    /// Temps entre le rappel et le début de l'événement, en minutes.
    static let calendarReminderLead = "calendarReminderLead"
    static let calendarAlertDuration = "calendarAlertDuration"
    static let calendarSoundEnabled = "calendarSoundEnabled"
    static let hourlyChimeEnabled = "hourlyChimeEnabled"
    static let hiddenCalendarIDs = "hiddenCalendarIDs"

    // Désactivés par défaut : les activer déclenche une demande de permission.
    static let weatherEnabled = "weatherEnabled"
    static let liveWaveformEnabled = "liveWaveformEnabled"

    static let shelfEnabled = "shelfEnabled"

    // Fonctions non documentées ou privées, désactivées par défaut.
    static let focusEnabled = "focusEnabled"
    static let incomingCallsEnabled = "incomingCallsEnabled"

    static let callIndicatorEnabled = "callIndicatorEnabled"
    static let cameraAlertsEnabled = "cameraAlertsEnabled"

    /// Valeurs utilisées tant que l'utilisateur n'a rien changé.
    // `[String: Any]` n'est pas `Sendable` pour Swift, mais ce dictionnaire n'est jamais modifié.
    nonisolated(unsafe) static let defaults: [String: Any] = [
        expandOnHover: true,
        hoverDelay: 0.2,
        hapticFeedback: true,
        naturalMovement: false,
        swipeToOpen: true,
        swipeToSkip: true,
        notchWidthOffset: 0.0,
        notchHeightOffset: 0.0,
        activeWidthOffset: 0.0,
        activeHeightOffset: 0.0,
        openWidthOffset: 0.0,
        openHeightOffset: 0.0,
        idleActivity: IdleActivity.music.rawValue,
        transparentWhenClosed: false,
        duoEnabled: true,
        pageButtons: PageButtonKind.defaultValue,
        timerSoundEnabled: true,
        updateCheckEnabled: true,
        shelfScreenshots: false,
        downloadsEnabled: true,
        islandStyle: IslandStyle.black.rawValue,
        glassShade: 0.25,
        islandColor: IslandColor.defaultHex,
        islandColorFollowsArtwork: false,
        accentColor: NotchletStyle.defaultAccentHex,
        displayID: 0,
        hideInFullscreen: true,
        musicColorStyle: MusicColorStyle.artwork.rawValue,
        musicSideButton: MusicSideButton.shuffle.rawValue,
        quickPeekEnabled: true,
        quickPeekDuration: 2.0,
        browserVideoEnabled: false,
        lyricsEnabled: false,
        lyricsOffset: 0.0,
        musicAnimatedBackground: true,
        widgetArtworkBackground: true,
        widgetLyrics: true,
        chargeAlertEnabled: true,
        lowBatteryAlertEnabled: true,
        lowBatteryThreshold: 20,
        lowBatterySoundEnabled: true,
        batteryAlertDuration: 3.0,
        batteryHidesPercentage: false,
        volumeHUDEnabled: false,
        brightnessHUDEnabled: false,
        volumeHUDDuration: 1.5,
        brightnessHUDDuration: 1.5,
        volumeBarStyle: HUDBarStyle.white.rawValue,
        brightnessBarStyle: HUDBarStyle.white.rawValue,
        volumeAnimationSpeed: HUDAnimationSpeed.fast.rawValue,
        brightnessAnimationSpeed: HUDAnimationSpeed.fast.rawValue,
        volumeShowsPercentage: false,
        brightnessShowsPercentage: false,
        hudShowsOutputDevice: true,
        bluetoothAlertsEnabled: false,
        bluetoothAlertDuration: 4.0,
        welcomeShown: false,
        showInDock: true,
        menuBarSymbol: MenuBarSymbol.capsule.rawValue,
        menuBarText: "",
        islandShortcut: IslandShortcut.none.rawValue,
        pageShortcutsEnabled: false,
        calendarEnabled: false,
        calendarReminderEnabled: true,
        calendarReminderLead: 10.0,
        calendarAlertDuration: 5.0,
        calendarSoundEnabled: true,
        hourlyChimeEnabled: false,
        weatherEnabled: false,
        liveWaveformEnabled: false,
        shelfEnabled: true,
        focusEnabled: false,
        incomingCallsEnabled: false,
        callIndicatorEnabled: true,
        cameraAlertsEnabled: true,
    ]
}

/// Raccourci clavier qui ouvre ou ferme l'île. Quelques combinaisons au choix plutôt qu'un
/// enregistreur de touches : elles évitent les raccourcis courants de macOS et des apps.
enum IslandShortcut: String, CaseIterable, Identifiable {
    case none, controlOptionN, optionCommandN, controlOptionSpace

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return String(localized: "Aucun")
        case .controlOptionN: return "⌃⌥N"
        case .optionCommandN: return "⌥⌘N"
        case .controlOptionSpace: return String(localized: "⌃⌥Espace")
        }
    }
}

/// Symbole proposé pour l'icône de la barre des menus.
enum MenuBarSymbol: String, CaseIterable, Identifiable {
    case capsule = "capsule.fill", music = "music.note", sparkles, bolt = "bolt.fill", star = "star.fill", heart = "heart.fill"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .capsule: return String(localized: "Pilule")
        case .music: return String(localized: "Note")
        case .sparkles: return String(localized: "Étincelles")
        case .bolt: return String(localized: "Éclair")
        case .star: return String(localized: "Étoile")
        case .heart: return String(localized: "Cœur")
        }
    }
}

/// Bouton de page de l'île ouverte. À côté de l'encoche, la place ne suffit que pour deux.
enum PageButtonKind: String, CaseIterable, Identifiable {
    case calendar, timer, shelf, clipboard

    static let limit = 2
    static let defaultValue = "calendar,shelf"

    var id: String { rawValue }

    /// Boutons choisis, dans l'ordre d'affichage, deux au plus. Le réglage est enregistré
    /// sous forme de texte : « calendar,shelf ».
    static func chosen(in value: String) -> [PageButtonKind] {
        let names = value.split(separator: ",").map(String.init)
        return Array(allCases.filter { names.contains($0.rawValue) }.prefix(limit))
    }

    static func value(for kinds: [PageButtonKind]) -> String {
        allCases.filter(kinds.contains).map(\.rawValue).joined(separator: ",")
    }
}

enum IdleActivity: String, CaseIterable, Identifiable {
    case none, music, calendar

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return String(localized: "Rien")
        case .music: return String(localized: "Musique")
        case .calendar: return String(localized: "Calendrier")
        }
    }

    var symbol: String {
        switch self {
        case .none: return "nosign"
        case .music: return "play.fill"
        case .calendar: return "calendar"
        }
    }
}
