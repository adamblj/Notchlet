# Notchlet pour Windows en Rust : plan

## But

Remplacer la version C#/WPF (`windows/`) par une version Rust, puis lui donner toutes les
options de la version Mac de Sami (jusqu'à la 0.5.1). On porte d'abord à l'identique, on
supprime le C# une fois la parité vérifiée, et seulement ensuite on ajoute les nouveautés.

Restent hors périmètre, comme dans la conception Windows : appels (entrants et en cours),
modes de concentration, retour haptique.

## Choix techniques

| Besoin | Crate | Remplace |
|---|---|---|
| API Windows (SMTC, Core Audio, DWM, registre, WinRT) | `windows` | P/Invoke + WinRT C# |
| Interface et animations | `slint` (rendu Skia ou femtovg) | WPF/XAML |
| Icône de notification | `tray-icon` | WinForms `NotifyIcon` |
| Réglages JSON | `serde` + `serde_json` | `System.Text.Json` |
| Téléchargement des favicons, météo | `ureq` | `HttpClient` |
| Décodage des images (pochette, favicon) | `image` | WPF `BitmapImage` |

Slint plutôt qu'egui : déclaratif comme le XAML, animations et ressorts intégrés, et
l'interface reste séparée de la logique comme aujourd'hui. On récupère le `HWND` de la
fenêtre Slint (fonction `raw-window-handle`) pour les styles Win32.

L'interface COM non documentée `IPolicyConfig` (choix de la sortie audio) n'existe pas dans
`windows` : on la déclare avec la macro `#[windows::core::interface]`, mêmes GUID que
`AudioOutput.cs`.

## Organisation

```
rust/
  Cargo.toml                  espace de travail
  notchlet-core/              logique pure, sans Windows, testée partout (cargo test)
  notchlet/                   exe Windows : fenêtre, services, interface .slint
    ui/                       fichiers .slint (île, lecteur, réglages)
    assets/Notchlet.ico
```

Le fichier de réglages reste `%AppData%\Notchlet\settings.json` avec les mêmes noms de
clés (`#[serde(rename_all = "PascalCase", default)]`) : les réglages actuels sont repris tels
quels, et une clé inconnue ou absente prend sa valeur par défaut.

## Étapes

### 0. Outils et squelette

1. Installer `rustup` (cible `x86_64-pc-windows-msvc`) ; les Build Tools MSVC sont déjà là
   pour .NET, sinon les ajouter.
2. Créer `rust/` avec les deux crates, un `main` qui ouvre une fenêtre Slint vide.
3. Ajouter `rust/target/` au `.gitignore`.

Vérification : `cargo build` et `cargo test` passent.

### 1. Noyau (`notchlet-core`), port 1:1 de `Notchlet.Core`

Chaque fichier C# devient un module, chaque fichier de test devient des `#[test]` dans le
module. Ordre (des feuilles vers le haut) :

1. `Spring`, `HoverTimer`, `SmoothProgress`, `PlaybackProgress`
2. `AudioLevel`, `AudioOutputIcon`, `AudioOutputLabel`, `FullscreenPolicy`
3. `ArtworkAccent`, `SiteIcon`
4. `ActivityQueue`, `BatteryAlertMonitor`, `Activities`
5. `IslandModel` (états fermé / ailes / ouvert, hauteur qui suit le contenu)
6. `AppSettings` + `SettingsStore` (écriture dans `.tmp` puis remplacement, fichier
   illisible = valeurs par défaut)

`IScheduler` et les événements `Changed` disparaissent : la file d'activités garde une
échéance (`deadline()`) que l'app confie à un seul minuteur, et chaque setter renvoie `true`
quand il a changé quelque chose. Les tests passent des `Instant` au lieu de `FakeScheduler`.

Vérification : tous les tests C# existent en Rust et passent (`cargo test -p notchlet-core`).

### 2. Fenêtre de l'île

Port de `IslandWindow`, `NativeMethods`, `Pixels`, `DispatcherScheduler`.

1. Fenêtre Slint sans bord, transparente, toujours devant, absente de la barre des tâches
   (`WS_EX_TOOLWINDOW`).
2. Fermée : clics transmis aux fenêtres dessous (`WS_EX_TRANSPARENT`), réactivés quand la
   souris entre dans la zone de l'île (suivi du curseur, comme en C#).
3. Position en haut au centre, échelle DPI par écran.
4. Trait au repos, île noire légèrement transparente, halo, ressort d'ouverture.
5. Masquage en plein écran (`SHQueryUserNotificationState`).
6. Icône de notification (Réglages, Quitter) et lancement au démarrage (clé `Run` de HKCU).

Vérification : lancée à la main, l'île ne bloque aucun clic fermée, s'ouvre au survol,
disparaît en plein écran.

### 3. Musique (parité avec le C#)

Port de `MediaService`, `SourceWindow`, `SiteIconService`, `AudioMeter`, `MusicOpenView`,
`ArtworkView`, `EqualizerBars`.

1. Session média via `GlobalSystemMediaTransportControlsSessionManager` : titre, artiste,
   pochette, position, lecture/pause/suivant/précédent.
2. Couleur tirée de la pochette, dégradé dans l'île ouverte.
3. Barre de progression fluide, aperçu rapide au changement de morceau.
4. Barres d'égaliseur pilotées par `IAudioMeterInformation`.
5. Vidéo sans image : nom et logo du site (favicon téléchargé, mis en cache).
6. Lecteur gardé 3 s entre deux vidéos ; clic sur l'île = ouvre la fenêtre qui joue.

### 4. Volume et sortie audio

Port de `AudioOutput` et `GlassSheen`.

1. Lecture/réglage du volume (`IAudioEndpointVolume`), notification de changement.
2. Liste des sorties (`IMMDeviceEnumerator`), icône casque/haut-parleur, choix via
   `IPolicyConfig`.
3. L'île grandit avec la liste (six sorties au plus), reflet de verre qui suit la souris.

### 5. Batterie et réglages

1. Batterie (`GetSystemPowerStatus` + notification `PowerSettingNotification`), icône,
   alertes charge / batterie faible.
2. Fenêtre de réglages Slint avec les réglages actuels du C#.

### 6. Bascule

1. Publier l'exe Rust (`cargo build --release`, icône via `embed-resource`) et comparer
   taille et RAM avec l'exe C#.
2. Tester une journée à la place de la version C#.
3. Supprimer `windows/` et mettre à jour le README et le script de publication.

### 7. Options de Sami absentes de la version Windows

Chaque option est ajoutée au noyau (réglage + logique testée), puis au service Windows,
puis à la fenêtre de réglages, avec les mêmes valeurs par défaut que sur Mac.

**Général**
- `expandOnHover`, `hoverDelay` (le délai existe, l'interrupteur non).
- `idleActivity` : rien / musique / calendrier.
- `transparentWhenClosed` : fond transparent au repos.
- `displayID` : choix de l'écran (`EnumDisplayMonitors`), 0 = automatique.
- `hideInFullscreen` : devient réglable.
- `notchWidthOffset`, `notchHeightOffset` : ajustement de la taille de la pilule.
- `swipeToOpen`, `swipeToSkip` : pas de geste de pavé tactile accessible aux apps sous
  Windows ; on lit la molette horizontale (`WM_MOUSEHWHEEL`) au-dessus de l'île.
- `naturalMovement` : sens du geste ci-dessus.

**Lecture en cours**
- `musicColorStyle` : pochette / coloré / dégradé / monochrome.
- `musicSideButton` : aléatoire / répéter (`TryChangeShuffleActiveAsync`,
  `TryChangeAutoRepeatModeAsync`) / favori. Le « like » Spotify n'a pas d'API côté
  Windows : le bouton favori ouvre Spotify sur le morceau, ou n'est pas proposé.
- Clic sur la pochette : ouvre l'app source (`SourceAppUserModelId` →
  `IApplicationActivationManager`).
- `liveWaveformEnabled` : onde sonore en direct (capture en boucle WASAPI ; le pic actuel
  suffit si la capture coûte trop).

**Batterie**
- `lowBatterySoundEnabled` (son via `PlaySoundW`), `batteryHidesPercentage`.

**HUD**
- Volume : `volumeHUDEnabled`, durée, style de barre (blanc / accent / lueur), vitesse
  (instantané / rapide / doux), pourcentage, `hudShowsOutputDevice`. Masquer le HUD natif
  de Windows reste à tester ; s'il n'est pas masquable, le nôtre s'affiche en plus.
- Luminosité : mêmes options, lecture par WMI (`WmiMonitorBrightnessEvent`), écrans
  intégrés seulement.

**Appareils**
- `bluetoothAlertsEnabled`, durée : `DeviceWatcher` sur les appareils Bluetooth, alerte à
  la connexion avec la batterie si elle est exposée.

**Calendrier** (jalon 2 de la conception Windows)
- `calendarEnabled`, rappel avant l'événement (`calendarReminderLead`), durée, son,
  `hiddenCalendarIDs`. Source : iCloud en CalDAV avec un mot de passe pour app rangé dans
  le Gestionnaire d'identifiants Windows, jamais le mot de passe Apple principal.
- `hourlyChimeEnabled` : carillon à l'heure pile.

**Météo**
- `weatherEnabled` : position par `Windows.Devices.Geolocation`, données Open-Meteo
  (même API que sur Mac) ; clic = ouvre l'app Météo.

**Étagère**
- `shelfEnabled` : déposer des fichiers sur l'île. Slint ne reçoit pas encore les fichiers
  glissés : on accepte `WM_DROPFILES` directement sur le `HWND`.

Ordre conseillé : Général, Lecture en cours, Batterie, HUD volume, Bluetooth, Météo,
Étagère, Calendrier (le plus long), HUD luminosité.

## Risques

- Slint et une fenêtre transparente cliquable-au-travers : à valider dès l'étape 2, avant
  de porter les vues. Repli : rendu Direct2D/DirectComposition avec `windows` seul.
- Glisser-déposer de fichiers et HUD natif : voir étape 7.
- Rien ne se teste sans lancer l'app sous Windows au-delà du noyau.
