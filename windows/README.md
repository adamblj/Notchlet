# Notchlet pour Windows

Une « Dynamic Island » pour Windows : une fine barre noire qui flotte en haut de l'écran principal,
qui s'ouvre au survol sur la musique en cours, l'heure et la batterie.
C'est une réécriture en C# / WPF de la version Mac : même design, même logique.

## Ce que fait l'app (jalon 1)

- **Une barre au repos**, qui flotte 5 points sous le haut de l'écran (le principal par défaut), au centre,
  comme l'île de l'iPhone (capsule de 100 × 6, halo gris flou pour rester visible sur fond
  sombre). Un PC n'a pas de barre des menus comme le Mac : une pilule cacherait le haut des
  fenêtres agrandies (onglets, barres de titre). La barre s'allonge quand un morceau est en
  cours ; les alertes la font grandir en pilule. En plein écran (vidéo, jeu, présentation), elle s'efface en fondu et revient de même. Tant que l'île est fermée,
  tous les clics la traversent ; elle est absente de la barre des tâches et d'Alt+Tab.
- **Survol** : pousse la souris tout en haut de l'écran, sur la barre ; après un délai réglable
  (0,2 s par défaut), l'île s'ouvre avec une animation « ressort ». Passer sur les onglets juste
  en dessous ne l'ouvre pas. Elle se referme quand la souris s'éloigne.
- **Taille** : île ouverte, tire un de ses coins du bas pour changer sa largeur (de 270 à 440)
  et sa hauteur (de 150 à 230), chacune de son côté ; l'île reste centrée et suit la souris en
  douceur. Rien ne grossit : la barre s'allonge, les boutons s'écartent ou se resserrent, et les
  lignes s'espacent. Elle reste ouverte quelques secondes si on lâche le coin en dehors. La taille
  est gardée ; un double-clic sur un coin revient à la taille d'origine. Fermée, l'île ne change pas.
  Au survol d'un coin, une poignée en verre, comme sur l'iPhone, surgit avec un petit rebond le
  long de l'arrondi, et grossit un peu quand on appuie.
- **Halo** : seulement autour de l'île fermée ; ouverte, il laisse la place à un fin contour gris.
- **Police** : Inter (licence SIL OFL), proche de la police d'Apple, intégrée à l'app.
- **Musique** : toute app qui publie ses médias à Windows (Spotify, Deezer, YouTube dans un
  navigateur, lecteur Windows…). Île ouverte, façon iPhone : pochette, titre, artiste,
  égaliseur qui suit le niveau du son joué par le PC, temps
  écoulé et restant, barre de progression qui avance en continu et qu'on clique ou fait glisser, précédent /
  lecture-pause / suivant, aux doubles triangles comme sur iPhone. Quand l'app ne propose pas le
  morceau précédent ou suivant (une vidéo seule dans un navigateur), le bouton devient −10 s ou
  +10 s ; sans position connue, il reste grisé. Le style de couleur se choisit dans les réglages : Dégradé (par défaut), la
  couleur la plus présente de la pochette (ou du logo du site) teinte l'égaliseur, la barre de
  progression et le haut de l'île, en un léger dégradé fondu dans le noir ; Coloré, la même
  couleur sans teinter l'île ; Monochrome, tout en blanc et la pochette en noir et blanc. Sans musique,
  l'île va du noir au gris. En pause, la pochette se grise et rapetisse. Le contenu apparaît flou et
  resserré, se dépliant depuis le haut, puis se précise, comme sur iPhone. L'île rebondit en
  s'ouvrant et rentre sans rebond ; si les effets d'animation sont désactivés dans Windows,
  tout se fait en simple fondu. Un clic sur le haut du lecteur (pochette, titre, artiste) met
  au premier plan l'app qui joue, ou l'onglet du navigateur qui joue ; à partir de la barre de
  progression et en dessous, un clic ne l'ouvre pas.
- **Volume** : à droite des commandes, un bouton en relief argenté, comme sur Mac (l'ordinateur,
  ou un casque si la sortie en est un), bleu sur un rond gris tant qu'il est ouvert, déplie l'île vers le bas avec une ligne de volume : une barre qu'on clique ou fait
  glisser, qui suit aussi les touches de volume du clavier. Un bouton à côté (dès qu'il y a une
  sortie audio) remplace le lecteur par la liste des sorties : le lecteur glisse vers le haut
  en se floutant, les pastilles de verre (icône, nom, carte son) arrivent une à une et l'île
  prend la hauteur de la liste. Une lumière douce suit la souris sur chaque pastille, qui grossit
  un peu au survol et s'enfonce à l'appui. La sortie active est cochée ; en choisir une en fait la
  sortie de Windows et la liste reste affichée, la coche passant sur la nouvelle sortie. Le même
  bouton, ou la sortie de la souris, ramène au lecteur.
  L'icône (casque ou haut-parleur) vient du type de la sortie donné par Windows, sinon de son
  nom, et change dès qu'une sortie est branchée ou débranchée. Comme sur Mac, un casque qui
  arrive (jack, AirPods, Bluetooth) devient aussitôt la sortie. La ligne s'efface au second
  clic ou quand l'île se ferme.
- **Logo du site** : quand un site ne fournit pas d'image, Chrome envoie son propre logo à
  Windows. Notchlet le repère, lit l'adresse du site dans la barre d'adresse de la fenêtre qui
  joue, et affiche le logo du site à la place : en entier s'il est déjà un carré plein, sinon
  recadré et centré sur un carré clair. Les vraies images, comme les miniatures YouTube, sont
  gardées. Le logo est téléchargé depuis le service d'icônes de Google, qui reçoit donc le nom
  du site ; s'il ne l'a pas, il est demandé au site lui-même.
- **Nom du site** : quand Chrome met une adresse sous le titre (« netflix.com », ou celle du
  lecteur intégré comme « ansembed.net »), Notchlet affiche le nom du site, pris dans le titre
  de la page (« Anime-Sama ») ou tiré de l'adresse (« Netflix »).
- **Aperçu rapide** : l'île s'ouvre 2 secondes quand le morceau change.
- **Sans musique** : l'heure, la date et la batterie dans l'île ouverte : une pile comme sur
  iPhone, sans chiffre, verte avec un éclair en charge.
- **Alertes de batterie** : l'île devient une pilule 3 secondes (batterie et pourcentage, qui
  arrivent en fondu une fois la pilule formée), et son halo change de couleur (le contour, île ouverte). Au branchement
  du chargeur, il passe au vert un instant en fondu. Sous 20 % (réglable), il passe au rouge
  orangé et le reste jusqu'au branchement (avec un son), et la pile de l'alerte est rouge (verte, sans éclair, au branchement). Rien sur un PC sans batterie.
- **Minuteur** : le bouton ⏲ (à gauche du lecteur, ou en haut à droite de l'heure) ouvre une page comme le
  minuteur de l'iPhone : une règle des minutes qu'on fait glisser (elle garde son élan), ou molette, ou clic.
  Elle part d'une minute et la minute choisie s'allume en blanc.
  Tant qu'on choisit, l'île reste ouverte ; un clic en dehors la ferme. « Lancer le minuteur » referme l'île :
  elle reste un simple trait, et un halo de la couleur d'accent en fait le tour dans le sens des aiguilles d'une montre en
  se vidant. Le bouton ⏲ rouvre la page pour mettre en pause, ajouter une minute ou arrêter. À la fin : une
  pilule « Terminé », un son et un halo. Réglages : son à la fin, halo qui se vide.
- **Apparence** (réglages, comme chez Sami) : couleur d'accent (Ambre, Bleu, Vert, Rose, Violet ou n'importe
  quelle couleur du nuancier) pour le minuteur, le bouton ⏲ et les réglages ; style de l'île ouverte : Noir,
  Couleur (la couleur choisie monte du bas), Néon (bord lumineux), Multicolore (arc-en-ciel qui tourne sur le bord)
  ou Verre (ce qu'il y a derrière l'île, flouté, avec l'opacité du voile sombre). Couleur et Néon peuvent prendre la couleur
  de la pochette. « Fond transparent au repos » cache le trait et son halo tant que la souris n'est pas dessus.
- **Comportement** (réglages, comme chez Sami) : ouvrir au survol ou non, et son délai ; un raccourci clavier
  global (Ctrl+Alt+N, Alt+Win+N ou Ctrl+Alt+Espace) ouvre l'île, qui se referme au même raccourci, à un clic en
  dehors ou au passage de la souris ; « Raccourcis des pages » : Ctrl+Alt+T ouvre le minuteur. Choix de l'écran
  (automatique : l'écran principal), même avec des échelles différentes ; « Masquer l'île en plein écran ».
  Tailles en curseurs, avec « Rétablir » : le trait au repos, le trait avec la musique, l'île ouverte.
- **Gestes** (pavé tactile à deux doigts, ou molette) : vers le bas sur le trait pour ouvrir l'île, vers le haut
  pour la fermer ; sur les côtés, morceau suivant ou précédent (sur le trait ou sur le lecteur). « Mouvement
  inversé » change le sens. Le trait laisse passer la souris : les gestes arrivent aussi à la fenêtre en dessous.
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
  -p:DebugType=none -o publish
```

Le résultat, `publish\Notchlet.exe` (environ 180 Mo), contient tout ce qu'il faut : pas
besoin d'installer .NET pour le lancer. Il n'est volontairement pas compressé : compressé,
il ne ferait que 75 Mo, mais .NET devrait décompresser toutes ses bibliothèques en mémoire
au lancement, soit 70 à 100 Mo de RAM en plus. Pour développer, `dotnet run --project src/Notchlet.Windows`.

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
│   ├── AudioOutputIcon.cs    casque ou haut-parleur d'après le type ou le nom de la sortie
│   ├── AudioOutputLabel.cs   nom de la sortie en titre et carte son
│   ├── IslandStyle.cs        styles de l'île ouverte, couleurs "#RRGGBB", préréglages d'accent
│   └── AppSettings.cs        réglages et leur fichier JSON
├── src/Notchlet.Windows/     app WPF
│   ├── IslandWindow.xaml     fenêtre transparente, forme, animation, survol
│   ├── Media/MediaService.cs  médias Windows (GlobalSystemMediaTransportControls)
│   ├── Media/AudioOutput.cs  volume et choix de la sortie audio (Core Audio)
│   ├── Power/BatteryService.cs  batterie (Windows.System.Power)
│   ├── Activities/           ce que l'île affiche fermée (musique, alertes)
│   ├── Views/                île ouverte (lecteur, heure, sorties), pochette, égaliseur, pile, reflet de verre
│   ├── SettingsWindow.xaml   réglages
│   └── TrayIcon.cs           icône de la zone de notification
└── tests/Notchlet.Core.Tests/
```
