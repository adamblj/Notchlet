# Notchlet pour Windows

Une « Dynamic Island » pour Windows : un trait noir discret en haut de l'écran principal,
qui s'ouvre au survol sur la musique en cours, l'heure et la batterie.
C'est une réécriture en C# / WPF de la version Mac : même design, même logique.

## Ce que fait l'app (jalon 1)

- **Un trait au repos**, en haut au centre de l'écran principal (100 × 6, liseré clair pour
  rester visible sur fond sombre). Un PC n'a pas de barre des menus comme le Mac : une pilule
  cacherait le haut des fenêtres agrandies (onglets, barres de titre). Le trait s'allonge
  quand un morceau est en cours. Les alertes le font grandir en pilule quelques secondes.
  Les clics passent à travers tout ce qui n'est pas l'île, absente de la barre des tâches
  et d'Alt+Tab.
- **Survol** : pousse la souris tout en haut de l'écran, sur le trait ; après un délai réglable
  (0,2 s par défaut), l'île s'ouvre avec une animation « ressort ». Passer sur les onglets juste
  en dessous ne l'ouvre pas. Elle se referme quand la souris s'éloigne.
- **Musique** : toute app qui publie ses médias à Windows (Spotify, Deezer, YouTube dans un
  navigateur, lecteur Windows…). Île ouverte : pochette, titre, artiste, barre de progression
  (un clic change la position), précédent / lecture-pause / suivant.
- **Logo du site** : quand un site ne fournit pas d'image, Chrome envoie son propre logo à
  Windows. Notchlet le repère, lit l'adresse du site dans la barre d'adresse de la fenêtre qui
  joue, et affiche le logo du site à la place (avec son domaine sous le titre s'il n'y a pas
  d'artiste). Les vraies images, comme les miniatures YouTube, sont gardées. Le logo est
  téléchargé depuis le service d'icônes de Google, qui reçoit donc le nom du site.
- **Aperçu rapide** : l'île s'ouvre 2 secondes quand le morceau change.
- **Sans musique** : l'heure, la date et la batterie dans l'île ouverte.
- **Alertes de batterie** : au branchement du chargeur et sous 20 %, quelques secondes dans
  l'île (avec un son pour la batterie faible). Rien sur un PC sans batterie.
- **Icône près de l'horloge** : un clic ouvre les réglages ; clic droit pour quitter.

À venir : le calendrier de l'iPhone (iCloud), le HUD volume, les appareils Bluetooth.

## Installer

Il faut Windows 10 (version 2004) ou Windows 11.

1. Récupère `Notchlet.exe` (voir « Construire » ci-dessous).
2. Lance-le. Windows SmartScreen peut afficher « Windows a protégé votre ordinateur » :
   l'app n'est pas signée (un certificat est payant), ce qui ne veut pas dire qu'un problème
   a été trouvé. Clique sur **Informations complémentaires**, puis **Exécuter quand même**.
3. Pour qu'elle se lance toute seule, coche « Ouvrir Notchlet au démarrage de Windows »
   dans les réglages.

Les réglages sont dans `%AppData%\Notchlet\settings.json`.

## Construire

Il faut le [SDK .NET 8](https://dotnet.microsoft.com/download/dotnet/8.0).

```powershell
cd windows
dotnet test tests/Notchlet.Core.Tests
dotnet publish src/Notchlet.Windows -c Release -r win-x64 --self-contained `
  -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true `
  -p:EnableCompressionInSingleFile=true -p:DebugType=none -o publish
```

Le résultat, `publish\Notchlet.exe` (environ 75 Mo), contient tout ce qu'il faut : pas
besoin d'installer .NET pour le lancer. Pour développer, `dotnet run --project src/Notchlet.Windows`.

Le projet compile aussi depuis Linux ou macOS (`EnableWindowsTargeting`), mais l'app ne
tourne que sous Windows.

## Organisation du code

```
windows/
├── src/Notchlet.Core/        logique sans dépendance Windows, testée sous tous les systèmes
│   ├── ActivityQueue.cs      file des activités brèves (alertes)
│   ├── IslandModel.cs        état ouvert / fermé, activité affichée, tailles de l'île
│   ├── HoverTimer.cs         délai de survol avant l'ouverture
│   ├── Spring.cs             ressort de l'animation (mêmes réglages que SwiftUI)
│   ├── BatteryAlertMonitor.cs  quand alerter (branchement, batterie faible)
│   ├── PlaybackProgress.cs   position estimée entre deux relevés, temps restant
│   └── AppSettings.cs        réglages et leur fichier JSON
├── src/Notchlet.Windows/     app WPF
│   ├── IslandWindow.xaml     fenêtre transparente, forme, animation, survol
│   ├── Media/MediaService.cs  médias Windows (GlobalSystemMediaTransportControls)
│   ├── Power/BatteryService.cs  batterie (Windows.System.Power)
│   ├── Activities/           ce que l'île affiche fermée (musique, alertes)
│   ├── Views/                île ouverte (lecteur, heure), pochette, égaliseur, pile
│   ├── SettingsWindow.xaml   réglages
│   └── TrayIcon.cs           icône de la zone de notification
└── tests/Notchlet.Core.Tests/
```
