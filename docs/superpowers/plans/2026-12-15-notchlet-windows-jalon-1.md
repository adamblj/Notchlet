# Notchlet pour Windows, jalon 1 : plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Une île noire en haut de l'écran Windows qui affiche la musique en cours, l'heure, la batterie et ses alertes, s'ouvre au survol, avec une icône de zone de notification et une fenêtre de réglages.

**Architecture:** `Notchlet.Core` (net8.0, sans dépendance Windows) porte toute la logique testable : file d'activités, tailles de l'île, minuterie de survol, ressort d'animation, règles d'alertes batterie, progression de lecture, réglages JSON. `Notchlet.Windows` (WPF) ne fait que brancher Windows (médias, batterie, registre) sur ce noyau et dessiner.

**Tech Stack:** .NET 8, WPF + WinForms (pour `NotifyIcon`), WinRT `Windows.Media.Control` et `Windows.System.Power` via `net8.0-windows10.0.19041.0`, xUnit.

**Spec:** `docs/superpowers/specs/2026-12-15-notchlet-windows-design.md`

## Global Constraints

- Tout le code Windows sous `windows/`. Le code Mac n'est pas touché.
- `Notchlet.Core` cible `net8.0` et ne référence aucune API Windows : ses tests tournent sous Linux.
- `Notchlet.Windows` cible `net8.0-windows10.0.19041.0` avec `EnableWindowsTargeting=true` (compilable depuis Linux).
- Aucune fonction d'appel (ni appels entrants ni indicateur d'appel).
- Ressort d'animation : réponse 0,42 s, amortissement 0,78.
- Tailles : ouverte 345 × 174 visibles ; fermée 190 × 32 ; ailes 34 (musique), 50 (batterie) ; rayons fermée haut 6 / bas 10, ouverte haut 9 / bas 26.
- Réglages par défaut : survol 0,2 s, aperçu rapide activé 2 s, alertes de charge et de batterie faible activées, seuil 20 %, durée d'alerte 3 s, lancement au démarrage désactivé.
- Réglages stockés dans `%AppData%\Notchlet\settings.json`.
- Textes d'interface en français ; commentaires en français, identifiants en anglais (comme le code Mac).

## Review Focus

1. Spotify ou le navigateur se ferme pendant la lecture : la session média disparaît, l'île revient à l'état sans musique sans planter (Task 5).
2. Pas de batterie (PC de bureau) : aucune alerte, la batterie n'apparaît pas dans l'île ouverte (Task 2, test `NoBattery_NeverAlerts`, et Task 6).
3. Fichier de réglages absent, vide ou corrompu : l'app démarre avec les valeurs par défaut (Task 3, test `Load_CorruptFile_ReturnsDefaults`).
4. Flux en direct ou durée inconnue (durée 0) : pas de division par zéro, la barre de progression est masquée (Task 2, test `Fraction_ZeroDuration_IsZero`).
5. Mise à l'échelle 125 % / 150 % et changement de résolution : l'île reste centrée en haut de l'écran principal (Task 4, positionnement en unités WPF recalculé sur `SystemEvents.DisplaySettingsChanged`).

---

### Task 1 : noyau de l'île (file d'activités, tailles, survol)

**Files:**
- Create: `windows/Notchlet.Windows.sln`, `windows/src/Notchlet.Core/Notchlet.Core.csproj`
- Create: `windows/src/Notchlet.Core/Activities.cs`, `ActivityQueue.cs`, `IslandModel.cs`, `HoverTimer.cs`
- Create: `windows/tests/Notchlet.Core.Tests/Notchlet.Core.Tests.csproj`, `ActivityQueueTests.cs`, `IslandModelTests.cs`, `HoverTimerTests.cs`
- Modify: `.gitignore` (ajouter `windows/**/bin/`, `windows/**/obj/`)

**Interfaces:**
- Produces:
  - `interface IActivity { string Id { get; } TimeSpan DisplayDuration { get; } double ClosedWing { get; } }`
  - `interface IScheduler { IDisposable Schedule(TimeSpan delay, Action action); }`
  - `class ActivityQueue(IScheduler)` : `IActivity? Current`, `void Enqueue(IActivity)`, `void ShowImmediately(IActivity)`, `void FinishCurrent()`, `event Action? Changed`
  - `enum IslandState { Closed, Open }`
  - `class IslandModel(ActivityQueue)` : `IslandState State`, `IActivity? Background`, `IActivity? Displayed`, `IslandShape Shape` (`record struct IslandShape(double Width, double Height, double TopRadius, double BottomRadius)`), `event Action? Changed`, constantes `OpenWidth=345`, `OpenHeight=174`, `ClosedWidth=190`, `ClosedHeight=32`
  - `class HoverTimer` : `bool Update(bool isInside, DateTime now, TimeSpan delay)`

- [ ] **Step 1 : tests qui échouent**

```csharp
// ActivityQueueTests (FakeScheduler garde les actions planifiées, RunNext() exécute la première)
[Fact] void Enqueue_First_BecomesCurrentAndSchedulesItsDuration()   // Current == a ; scheduler.Delays == [a.DisplayDuration]
[Fact] void Enqueue_SameId_IsIgnored()                             // Enqueue(a), Enqueue(a') même Id → Count == 1
[Fact] void FinishCurrent_MovesToNext()                            // a, b → RunNext() → Current == b
[Fact] void ShowImmediately_ReplacesSameIdAndGoesFirst()            // a, hud1 ; ShowImmediately(hud2 même Id que hud1) → Current == hud2, hud1 absent
[Fact] void ShowImmediately_RestartsTimer()                         // l'ancienne planification est Dispose()
// IslandModelTests
[Fact] void Displayed_PrefersTransientOverBackground()
[Fact] void ClosedShape_AddsWingsOfDisplayedActivity()              // musique : Width == 190 + 2*6 + 2*34
[Fact] void ClosedShape_NoActivity_IsBarePill()                     // Width == 190 + 12, Height == 32, radii 6/10
[Fact] void OpenShape_UsesOpenSize()                                // Width == 345 + 2*9, Height == 174, radii 9/26
// HoverTimerTests (portés de Tests/NotchletTests/HoverTimerTests.swift)
[Fact] void FiresOnlyAfterDelay()        [Fact] void LeavingResets()        [Fact] void ZeroDelay_FiresImmediately()
```

- [ ] **Step 2 :** `dotnet test windows/tests/Notchlet.Core.Tests` → échec de compilation (types absents).
- [ ] **Step 3 :** implémenter. `ActivityQueue` suit `NotchViewModel.enqueue/showImmediately/finishCurrentTransient` ; `IslandModel.Shape` suit `closedSize`/`openSize` de `NotchViewModel.swift` (largeur fermée = `ClosedWidth + 2*TopRadius + 2*wing`).
- [ ] **Step 4 :** `dotnet test windows/tests/Notchlet.Core.Tests` → tous PASS.
- [ ] **Step 5 :** commit « Ajoute le noyau de l'île pour Windows ».

### Task 2 : batterie, progression de lecture, ressort

**Files:**
- Create: `windows/src/Notchlet.Core/BatteryAlertMonitor.cs`, `PlaybackProgress.cs`, `Spring.cs`
- Test: `BatteryAlertMonitorTests.cs`, `PlaybackProgressTests.cs`, `SpringTests.cs`

**Interfaces:**
- Produces:
  - `abstract record BatteryAlert { record Charging(int Level); record Low(int Level); }`
  - `class BatteryAlertMonitor` : `BatteryAlert? Update(int? level, bool isPluggedIn, int threshold)` (logique de `BatteryAlertMonitor` Swift ; `level == null` → `null` sans changer l'état)
  - `record PlaybackProgress(TimeSpan Position, TimeSpan Duration, bool IsPlaying, DateTime UpdatedAt)` : `TimeSpan EstimatedPosition(DateTime now)` (avance avec le temps si en lecture, bornée à `Duration`), `double Fraction(DateTime now)` (0 si `Duration <= 0`), `static string FormatRemaining(TimeSpan remaining)` → `"-1:05"`, `"-1:02:03"`
  - `class Spring(double response = 0.42, double damping = 0.78)` : `double Value`, `double Target`, `bool IsSettled`, `void Step(double dt)` (ressort amorti : raideur `(2π/response)²`, frottement `4π·damping/response`, sous-pas de 1/240 s ; `IsSettled` quand |écart| < 0,01 et |vitesse| < 0,01, alors `Value = Target`)

- [ ] **Step 1 : tests qui échouent**

```csharp
[Fact] void FirstReading_PluggedIn_NoAlert()          [Fact] void Plugging_GivesCharging()   // false puis true → Charging(level)
[Fact] void CrossingThreshold_GivesLowOnce()          // 21 → null, 20 → Low(20), 19 → null
[Fact] void Recharging_RearmsLowAlert()               // Low, branché, débranché à 18 → Low(18)
[Fact] void NoBattery_NeverAlerts()                   // level null répété → toujours null
[Fact] void EstimatedPosition_AdvancesWhilePlaying()  // pos 10 s, +3 s → 13 s ; en pause → 10 s
[Fact] void EstimatedPosition_ClampsToDuration()
[Fact] void Fraction_ZeroDuration_IsZero()
[Fact] void FormatRemaining_Formats()                 // 65 s → "-1:05" ; 3723 s → "-1:02:03"
[Fact] void Spring_SettlesOnTarget()                  // 0 → 100, Step(1/60) × 120 → IsSettled, Value == 100
[Fact] void Spring_OvershootsSlightly()               // max(Value) > 100 et < 110 (amortissement 0,78)
```

- [ ] **Step 2 :** `dotnet test` → échec de compilation.
- [ ] **Step 3 :** implémenter les trois fichiers.
- [ ] **Step 4 :** `dotnet test` → PASS.
- [ ] **Step 5 :** commit « Ajoute alertes batterie, progression et ressort au noyau ».

### Task 3 : réglages

**Files:**
- Create: `windows/src/Notchlet.Core/AppSettings.cs`
- Test: `AppSettingsTests.cs`

**Interfaces:**
- Produces:
  - `record AppSettings` avec valeurs par défaut des Global Constraints : `double HoverDelaySeconds = 0.2`, `bool QuickPeekEnabled = true`, `double QuickPeekSeconds = 2`, `bool ChargeAlertEnabled = true`, `bool LowBatteryAlertEnabled = true`, `int LowBatteryThreshold = 20`, `double BatteryAlertSeconds = 3`, `bool LaunchAtLogin = false`
  - `class SettingsStore(string path)` : `AppSettings Load()`, `void Save(AppSettings)` (crée le dossier ; écriture dans un fichier temporaire puis remplacement), `event Action<AppSettings>? Saved`

- [ ] **Step 1 : tests qui échouent** : `Load_MissingFile_ReturnsDefaults`, `Load_CorruptFile_ReturnsDefaults` (contenu `"{pas du json"`), `SaveThenLoad_RoundTrips`, `Load_PartialFile_KeepsDefaultsForMissingKeys` (`{"LowBatteryThreshold":10}` → seuil 10, survol 0,2).
- [ ] **Step 2 :** `dotnet test` → échec.
- [ ] **Step 3 :** implémenter avec `System.Text.Json`.
- [ ] **Step 4 :** `dotnet test` → PASS.
- [ ] **Step 5 :** commit « Ajoute les réglages de la version Windows ».

### Task 4 : fenêtre de l'île et icône de notification

**Files:**
- Create: `windows/src/Notchlet.Windows/Notchlet.Windows.csproj` (`WinExe`, `UseWPF`, `UseWindowsForms`, référence `Notchlet.Core`), `App.xaml(.cs)`, `IslandWindow.xaml(.cs)`, `IslandShapeGeometry.cs`, `DispatcherScheduler.cs`, `NativeMethods.cs`, `TrayIcon.cs`

**Interfaces:**
- Consumes: `IslandModel`, `ActivityQueue`, `IScheduler`, `HoverTimer`, `Spring`, `SettingsStore`.
- Produces: `IslandWindow(IslandModel model, SettingsStore settings)` avec `ContentPresenter ClosedLeft`, `ClosedRight`, `OpenContent` ; `static Geometry IslandShapeGeometry.Create(double width, double height, double top, double bottom)` (tracé de `NotchShape.swift`) ; `class DispatcherScheduler : IScheduler`.

Décisions :
- Fenêtre sans bordure, `AllowsTransparency`, fond `Transparent` (les zones transparentes laissent passer les clics), `Topmost`, `ShowInTaskbar=false`, style étendu `WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE` posé dans `SourceInitialized`. Taille fixe 420 × 260, centrée en haut de `SystemParameters.PrimaryScreenWidth` ; repositionnée sur `SystemEvents.DisplaySettingsChanged`.
- La forme est un `Path` noir dont la géométrie est recalculée à chaque image (`CompositionTarget.Rendering`) à partir de quatre `Spring` (largeur, hauteur, rayon haut, rayon bas) ; le rendu s'arrête quand les quatre sont au repos.
- Survol : `DispatcherTimer` à 50 ms, `GetCursorPos` converti en unités WPF, comparé au rectangle de la forme courante (+ 8 px de marge une fois ouverte) ; `HoverTimer` décide l'ouverture ; sortie de la zone → fermeture, sauf pendant un aperçu rapide.
- Icône de notification (`NotifyIcon`) : menu « Réglages… » et « Quitter ». Une seule instance (`Mutex` nommé `Notchlet.Windows.SingleInstance`).

- [ ] **Step 1 :** écrire les fichiers.
- [ ] **Step 2 :** `dotnet build windows/Notchlet.Windows.sln` → `Build succeeded`, 0 erreur.
- [ ] **Step 3 :** `dotnet test windows/tests/Notchlet.Core.Tests` → toujours PASS.
- [ ] **Step 4 :** commit « Ajoute la fenêtre de l'île Windows ».

### Task 5 : musique

**Files:**
- Create: `windows/src/Notchlet.Windows/Media/MediaService.cs`, `Activities/MusicActivity.cs`, `Views/MusicClosedView.xaml(.cs)`, `Views/MusicOpenView.xaml(.cs)`, `Views/EqualizerBars.cs`
- Modify: `App.xaml.cs` (brancher le service), `IslandWindow.xaml.cs` (choisir les vues)

**Interfaces:**
- Consumes: `PlaybackProgress`, `IslandModel.Background`, `IActivity`.
- Produces: `class MediaService` : `TrackInfo? Track` (`record TrackInfo(string Title, string Artist, BitmapImage? Artwork, string SourceAppId)`), `PlaybackProgress? Progress`, `event Action? Changed`, `event Action? TrackChanged`, `Task PlayPauseAsync()`, `NextAsync()`, `PreviousAsync()`, `SeekAsync(TimeSpan)`, `Task StartAsync()` ; `MusicActivity : IActivity` (`Id = "music"`, aile 34).

Décisions :
- `GlobalSystemMediaTransportControlsSessionManager` : suivre `CurrentSessionChanged`, puis `MediaPropertiesChanged`, `PlaybackInfoChanged`, `TimelinePropertiesChanged` de la session courante. Tous les évènements repassent sur le thread de l'interface. Toute exception d'une session (app fermée) → `Track = null`.
- Pochette : `Thumbnail.OpenReadAsync()` → `BitmapImage` gelé ; échec → `null`, la vue montre un carré gris avec une note.
- Fermée : pochette 20 × 20 arrondie 4 à gauche, égaliseur 4 barres (largeur 3, hauteur 4 + 10·|sin(6t + 1,3i)|, 3 en pause) à droite.
- Ouverte : pochette 64 × 64, titre, artiste, barre de progression cliquable (masquée si durée 0), temps restant, boutons précédent / lecture-pause / suivant (police Segoe Fluent Icons).
- Aperçu rapide : sur `TrackChanged`, si activé, ouvrir pendant `QuickPeekSeconds`.

- [ ] **Step 1 :** écrire les fichiers.
- [ ] **Step 2 :** `dotnet build windows/Notchlet.Windows.sln` → succès.
- [ ] **Step 3 :** commit « Affiche la musique dans l'île Windows ».

### Task 6 : batterie, heure et date

**Files:**
- Create: `windows/src/Notchlet.Windows/Power/BatteryService.cs`, `Activities/BatteryAlertActivity.cs`, `Views/IdleOpenView.xaml(.cs)`, `Views/BatteryIcon.cs`

**Interfaces:**
- Consumes: `BatteryAlertMonitor`, `ActivityQueue.Enqueue`, `AppSettings`.
- Produces: `class BatteryService` : `int? Level`, `bool IsPluggedIn`, `bool IsCharging`, `event Action? Changed`, `event Action<BatteryAlert>? Alert` ; `BatteryAlertActivity(BatteryAlert, TimeSpan)` (`Id` `battery.charging` / `battery.low`, aile 50).

Décisions :
- `Windows.System.Power.PowerManager` : `BatteryStatus == NotPresent` → `Level = null`. Évènements `RemainingChargePercentChanged`, `PowerSupplyStatusChanged`, `BatteryStatusChanged`.
- Couleurs : vert `#34C759` en charge, rouge `#FF3B30` faible ; son `SystemSounds.Exclamation` pour la batterie faible.
- Vue ouverte sans musique : heure en grand (`HH:mm`), date (`dddd d MMMM`, culture fr-FR), batterie à droite si présente. Rafraîchie chaque seconde seulement quand l'île est ouverte.

- [ ] **Step 1 :** écrire les fichiers.
- [ ] **Step 2 :** `dotnet build` → succès.
- [ ] **Step 3 :** commit « Affiche la batterie et l'heure dans l'île Windows ».

### Task 7 : fenêtre de réglages, lancement au démarrage, documentation

**Files:**
- Create: `windows/src/Notchlet.Windows/SettingsWindow.xaml(.cs)`, `StartupRegistration.cs`, `windows/README.md`
- Modify: `README.md` (une section « Version Windows » qui renvoie à `windows/README.md`)

**Interfaces:**
- Consumes: `SettingsStore`, `AppSettings`.
- Produces: `static class StartupRegistration { bool IsEnabled(); void SetEnabled(bool) }` (clé `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`, valeur `Notchlet`, chemin de l'exe entre guillemets).

Décisions : fenêtre sombre simple, curseurs et cases pour chaque champ de `AppSettings` ; chaque changement enregistre tout de suite. `windows/README.md` explique comment compiler (`dotnet publish -c Release -r win-x64 --self-contained`) et lancer, et l'avertissement SmartScreen.

- [ ] **Step 1 :** écrire les fichiers.
- [ ] **Step 2 :** `dotnet build` et `dotnet test` → succès.
- [ ] **Step 3 :** `dotnet publish windows/src/Notchlet.Windows -c Release -r win-x64 --self-contained -p:PublishSingleFile=true` → produit `Notchlet.Windows.exe`.
- [ ] **Step 4 :** commit « Ajoute les réglages et la documentation de la version Windows ».
