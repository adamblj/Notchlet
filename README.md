<p align="center">
  <img src="Sources/Notchlet/Assets.xcassets/AppIcon.appiconset/icon_256.png" alt="Logo Notchlet" width="128">
</p>

<h1 align="center">Notchlet</h1>

<p align="center">
  <strong>Une « Dynamic Island » pour Mac, posée sur l'encoche.</strong><br>
  Musique, batterie, HUD, calendrier, appareils Bluetooth et étagère de fichiers, en Swift, SwiftUI et AppKit.
</p>

<p align="center">
  <img src="docs/apercu.png" alt="Captures de Notchlet dans l'encoche : lecteur de musique, calendrier avec sélecteur de jour, étagère de fichiers, minuteur, presse-papiers et écran de repos" width="100%">
</p>

<p align="center">
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white">
  <img alt="SwiftUI" src="https://img.shields.io/badge/SwiftUI-AppKit-0D96F6?logo=swift&logoColor=white">
  <a href="https://github.com/sami-krm/Notchlet/releases"><img alt="Release" src="https://img.shields.io/github/v/release/sami-krm/Notchlet?include_prereleases&label=release"></a>
  <a href="LICENSE"><img alt="Licence MIT" src="https://img.shields.io/badge/licence-MIT-green"></a>
</p>

<p align="center">
  <a href="https://github.com/sami-krm/Notchlet/releases"><strong>⬇️ Télécharger la dernière version</strong></a>
</p>

> Projet personnel inspiré d'Alcove, sans en reprendre le code ni les ressources.

---

## Sommaire

- [Installation](#installation)
- [Ce que fait l'app](#ce-que-fait-lapp)
- [Réglages](#réglages)
- [Permissions](#permissions)
- [Lancer le projet](#lancer-le-projet)
- [Organisation du code](#organisation-du-code)
- [Construire le paquet](#construire-le-paquet)
- [Version Windows](#version-windows)
- [Licence](#licence)

## Installation

Il faut macOS 13 ou plus récent. L'app a été testée sur macOS 15 avec un Mac Apple Silicon à encoche.

1. Télécharge `Notchlet-x.y.z.zip` depuis la page [Releases](../../releases).
2. Ouvre le zip et place `Notchlet.app` dans le dossier Applications.
3. Ouvre l'app. macOS affiche : « Apple n'a pas pu confirmer que « Notchlet » ne contenait pas de logiciel malveillant… ». C'est attendu : l'app n'est pas notarisée par Apple (cela demande un compte développeur payant), ce qui ne veut pas dire qu'un problème a été trouvé. Clique sur **Terminé**.
4. Va dans Réglages Système > Confidentialité et sécurité, descends jusqu'à la section Sécurité, clique sur **Ouvrir quand même** à côté de la ligne sur Notchlet, confirme avec ton mot de passe ou Touch ID, puis clique encore sur **Ouvrir quand même**.

À refaire une fois à chaque nouvelle version. Depuis macOS 15, le clic droit > Ouvrir ne suffit plus.

Autre méthode, dans le Terminal : cette commande retire le marqueur « téléchargé d'Internet » de l'app, si elle est dans Applications.

```bash
xattr -dr com.apple.quarantine /Applications/Notchlet.app
```

**Avec Homebrew**, depuis ce dépôt (aucune permission supplémentaire) :

```bash
brew tap sami-krm/notchlet https://github.com/sami-krm/Notchlet
```

```bash
brew install --cask notchlet
```

Le premier lancement demande la même autorisation que ci-dessus. Les mises à jour se font ensuite depuis l'app, dans Réglages > À propos.

L'app a son icône dans le Dock (un clic ouvre les réglages) et une pilule dans la barre des menus.

Ouvre l'app seulement si tu fais confiance à sa source : télécharge-la depuis cette page, et lis le code si tu veux vérifier ce qu'elle fait.

**Mise à jour :** remplace l'ancienne app dans Applications. macOS peut te redemander les permissions. Si le HUD ne répond plus alors que Notchlet paraît déjà autorisé, retire-le de la liste Accessibilité avec le bouton −, puis ajoute-le de nouveau.

## Ce que fait l'app

- Une île noire posée sur l'encoche, ou une pilule simulée en haut de l'écran sur les Mac sans encoche.
- **Survol** : après un délai réglable, l'île s'ouvre avec une animation « spring », avec un retour haptique sur les Mac équipés. Elle se referme quand la souris s'éloigne. Pour économiser la batterie, Notchlet ne lit la position de la souris que lorsqu'elle approche de l'encoche ou que l'île est ouverte.
- **Live activity** : quand Spotify ou Musique joue, l'île s'élargit et affiche la pochette à gauche (elle glisse dans le sens du saut quand le morceau change) et un égaliseur animé à droite. Cet égaliseur est une animation : il ne suit pas réellement le son.
- **Île ouverte avec musique** : pochette (un clic ouvre Spotify ou Musique), titre, artiste, barre de progression (clique ou fais-la glisser pour avancer ou reculer), temps restant, précédent / lecture-pause / suivant, un bouton au choix (aléatoire, répétition ou favoris ; avec Spotify, les favoris passent par son raccourci ⌥⇧B, qui demande l'Accessibilité et met Spotify au premier plan un instant) et un bouton de sortie audio qui affiche la ligne de volume. Son icône (Mac, AirPods, enceinte…) est en relief, comme à la connexion Bluetooth, et prend la couleur d'accent quand la ligne de volume est ouverte. Au bout de cette ligne, un menu change la sortie (AirPods, haut-parleurs, écran…), comme le menu Son de macOS, sans permission.
- **Minuteur** (bouton ⏲ de l'île ouverte, à choisir dans Général > Boutons de l'île ouverte ; rubrique Minuteur) : la durée se choisit comme sur l'iPhone, en faisant défiler une règle de minutes (1 à 180) au trackpad depuis 0, avec un petit retour haptique à chaque minute, puis « Lancer le minuteur » (macOS 14 ou plus récent ; avant, durées toutes prêtes de 1 à 45 min ou au choix) ; pause, reprise, +1 min, arrêt. Le temps restant s'affiche dans l'île fermée ; à la fin, une alerte et un son (désactivable). Aucune permission.
- **Mode Duo** (Réglages > Général, activé par défaut) : quand deux activités tournent en même temps (musique, minuteur, appel), elles se partagent l'île fermée, par exemple la pochette à gauche et le minuteur à droite.
- **Mises à jour** (Réglages > À propos) : au lancement, Notchlet consulte la liste publique des versions sur GitHub et signale une seule fois dans l'île une version plus récente. Rien ne s'installe sans ton clic. **« Installer et relancer »** télécharge le zip de la version, compare son empreinte SHA-256 à celle publiée par GitHub, vérifie l'identifiant, le numéro de version et la signature de l'app, puis remplace Notchlet et le relance (l'ancienne version revient si l'échange échoue). Comme l'app est signée en ad hoc, macOS peut redemander les permissions déjà accordées (Accessibilité notamment). Si l'app ne peut pas se remplacer (dossier protégé, copie lancée depuis le zip ou depuis Xcode), « Télécharger » ouvre la page de la version. La recherche au lancement se désactive. Au premier lancement d'une version plus récente, l'île s'ouvre une fois sur ses **nouveautés** (les titres de la page de la version sur GitHub), avec un lien pour tout lire.
- **Vidéos du navigateur** (désactivé par défaut, rubrique Lecture en cours) : une vidéo YouTube, Twitch ou d'un autre site, lue dans Chrome, Brave, Edge, Vivaldi ou Safari, s'affiche comme un morceau, avec sa miniature, son titre, sa progression, la lecture-pause, et deux boutons qui reculent ou avancent de 10 secondes. Notchlet interroge l'onglet actif de chaque fenêtre toutes les deux secondes pendant la lecture, et ignore les vidéos muettes. Sans vidéo en cours, il attend qu'un navigateur émette du son pour l'interroger (macOS 14.2 ou plus récent, sans permission ; sinon toutes les 6 secondes), ce qui évite de lancer un script en continu. La musique qui joue garde la priorité. Il faut autoriser une fois le JavaScript dans le navigateur : dans Chrome, *Présentation > Développeur > Autoriser JavaScript à partir des événements Apple* ; dans Safari, *Réglages > Avancées > Afficher les fonctionnalités pour les développeurs*, puis *Développement > Autoriser JavaScript à partir des événements Apple*. Arc et Firefox ne sont pas pris en charge.
- **Île ouverte sans musique** : l'heure, la date, la batterie (orange à 30 % et moins, rouge à 20 % et moins, verte en charge), la météo du jour et le prochain événement, avec « Rejoindre » s'il a une visio.
- **Aperçu rapide** : l'île s'ouvre quelques secondes quand le morceau change.
- **Styles de couleur** : pochette (fond flou qui bouge lentement pendant la lecture, comme un fond vivant ; à couper dans les réglages, et immobile avec « Réduire les animations »), coloré (couleur de la pochette sur l'égaliseur et la progression), dégradé (fond coloré), monochrome (noir et blanc).
- **Paroles synchronisées** (à activer dans Lecture en cours) : la ligne chantée remplace l'artiste sous le titre, île ouverte, dans la couleur de la musique. Les paroles viennent de [LRCLIB](https://lrclib.net), une base libre et sans compte : Notchlet lui envoie le titre et l'artiste de chaque morceau, rien d'autre. Aucune permission. Certains morceaux n'ont pas de paroles synchronisées. Un curseur « Avance des paroles » (−2 à +2 s) recale celles qui arrivent trop tôt ou trop tard.
- **Gestes au trackpad**, à deux doigts sur l'île : vers le bas pour ouvrir, vers le haut pour fermer, vers la gauche pour le morceau suivant, vers la droite pour le précédent. Sur les autres pages de l'île ouverte (étagère, calendrier, presse-papiers, minuteur), le glissement horizontal fait défiler la page sans changer de morceau.
- **Alertes de batterie** : quelques secondes dans l'île au branchement du chargeur et quand la batterie passe sous le seuil, avec un son (ceux de macOS). L'alerte s'affiche à la place de la musique, qui revient ensuite. Île ouverte, elle s'affiche sous l'encoche.
- **HUD volume et luminosité** (à activer dans leurs rubriques) : remplace les HUD de macOS par une jauge dans l'île, avec le nom de la sortie audio. Avec Maj, Option, Contrôle ou Commande, les touches restent gérées par macOS.
- **Appareils Bluetooth** (à activer dans la rubrique Appareils) : à la connexion, l'île affiche l'icône de l'appareil en relief (AirPods, AirPods Pro, AirPods Max, casque, iPhone, iPad, Apple Watch, Mac…), avec un dégradé métallique, une ombre, un quart de tour en 3D et un reflet qui la traverse (sans pivot ni reflet si « Réduire les animations » est activé), puis son nom, et sa batterie dans un anneau qui se remplit (vert, rouge à 20 % et moins). Les iPhone, iPad, montres et Mac sont reconnus à leur nom. Pour des écouteurs, c'est le niveau le plus faible des deux.
- **Calendrier** (à activer dans la rubrique Calendrier) : dans l'île ouverte, les événements du jour à gauche (trois au plus, sinon deux et le nombre des autres ; un clic sur un événement ouvre Calendrier) et, en bas à droite, le jour entre deux flèches pour passer à la veille ou au lendemain (un clic sur la date revient à aujourd'hui), un rappel avant chaque événement, et un bouton « Rejoindre » (icône de caméra) pour Google Meet, Microsoft Teams, Zoom et Webex. Avec de la musique, un bouton à droite de l'encoche passe du lecteur aux événements. Sans musique, l'accueil montre le prochain événement sous l'heure, et le même bouton ouvre la liste. Sans événement, la page indique « Aucun événement à venir ». **Mini-agenda** : avec « Calendrier » comme activité au repos (Général), l'île fermée montre le compte à rebours du prochain événement, et dessous son titre et le nombre d'événements qui restent aujourd'hui.
- **Carillon** (à activer dans la rubrique Calendrier) : un son de macOS à chaque heure pile.
- **Météo** (à activer dans la rubrique Météo) : température et conditions locales dans l'île ouverte, quand aucune musique ne joue, avec le minimum et le maximum du jour, et le risque de pluie à partir de 20 %. Un clic sur la météo ouvre l'app Météo.
- **Onde sonore** (à activer dans Lecture en cours, macOS 14.2 ou plus récent) : les barres suivent le niveau réel du son pendant la lecture.
- **Widget « Lecture en cours »** (macOS 14 ou plus récent) : pochette (aussi floutée en fond), titre, artiste, état de lecture et barre de progression sur le bureau ou dans le Centre de notifications, en petit ou moyen format. Le moyen format affiche aussi le temps écoulé et le temps restant. Si les paroles synchronisées sont activées, la ligne chantée s'affiche entre le titre et la barre. Pour l'ajouter : clic droit sur le bureau, *Modifier les widgets…*, puis cherche Notchlet. Aucune permission de plus. Notchlet écrit le morceau dans `~/Library/Application Support/Notchlet/Widget/`, que le widget a seulement le droit de lire : sans compte développeur Apple, l'app et son widget ne peuvent pas partager de dossier autrement. La barre, les temps et les paroles avancent seuls pendant la lecture ; macOS peut décaler une ligne de paroles d'une seconde ou deux. La rubrique Widgets des réglages permet de retirer la pochette floutée du fond ou les paroles ; les trois widgets prennent la couleur d'accent de Notchlet. La pastille de lecture n'est pas cliquable : les boutons de widget exigent une app signée par un compte développeur Apple. Notchlet fermé, le widget garde le dernier morceau connu.
- **Widgets « Minuteur » et « Étagère »** (macOS 14 ou plus récent) : le minuteur lancé depuis l'île décompte seul sur le bureau, avec sa barre, et affiche « En pause » quand il l'est. L'étagère montre ses quatre derniers fichiers avec leur aperçu (en petit ou moyen format) et le nombre total. Ces widgets ne sont pas cliquables : l'étagère ne dure que le temps de la session, et Notchlet fermé, le widget garde les derniers fichiers connus.

<p align="center">
  <img src="docs/widgets.png" alt="Widgets de bureau Notchlet : Lecture en cours (avec paroles), Étagère et Minuteur, en taille moyenne et petite" width="100%">
</p>

- **Modes de concentration** (à activer dans sa rubrique, avec l'Accès complet au disque) : l'île signale le début et la fin d'un mode. Fonction fragile : une concentration programmée peut ne pas être détectée.
- **Appel en cours** (activé par défaut) : quand une app utilise le micro depuis quelques secondes, l'île affiche la durée et un bouton pour couper le micro. L'app ne sait pas s'il s'agit vraiment d'un appel : un mémo vocal ou la dictée l'allument aussi. Le son n'est jamais écouté.
- **Caméra** (activée par défaut, rubrique Appels) : l'île s'allume quand une app allume ou éteint la caméra (intégrée, externe ou iPhone en Continuité). Notchlet demande seulement à macOS si une caméra tourne, sans voir l'image. Aucune permission.
- **Appels entrants** (à activer dans la rubrique Appels, avec l'Accessibilité) : l'île s'ouvre sur le nom de l'appelant, avec les boutons Accepter et Refuser. Fonction fragile : elle lit les bannières de notification, dont le format n'est pas documenté. Rien n'est enregistré.
- **Étagère de fichiers** : glisse un fichier vers l'encoche pour le déposer. Un texte ou un lien glissé depuis une autre app devient un petit fichier (`.txt`, ou raccourci web `.webloc` qui s'ouvre dans le navigateur), créé dans le dossier temporaire. Double-clique sur un élément pour l'ouvrir, double-clique pour l'ouvrir, ou fais-le glisser ailleurs. Clic droit : ouvrir, afficher dans le Finder, **partager** (AirDrop, Messages, Mail… via le menu de partage du système) ou retirer. Elle garde de simples raccourcis jusqu'à la fermeture de l'app : les fichiers ne sont ni copiés, ni déplacés, ni supprimés. Les images, PDF et vidéos s'affichent avec leur aperçu Quick Look.
- **Presse-papiers récent** (à activer dans la rubrique Étagère, désactivé par défaut ; puis bouton de page à choisir dans Général > Boutons de l'île ouverte) : les cinq derniers textes copiés ; un clic en recopie un, qui reste à sa place dans la liste et s'allume un instant ; clic droit pour le retirer de la liste ou l'**épingler** (trois au plus, toujours en tête). Notchlet regarde une fois par seconde si le presse-papiers a changé, ne lit que le texte, ignore ce que les gestionnaires de mots de passe marquent comme secret (convention nspasteboard.org) et oublie les textes récents à la fermeture. Les textes épinglés sont gardés en clair dans les réglages de Notchlet. Aucune permission.
- **AirDrop en un clic** : à droite de l'étagère, dès qu'elle contient un fichier, un bouton AirDrop qui s'éclaire au survol. Un clic ouvre directement le choix du destinataire AirDrop pour tout ce qui est sur l'étagère (API de partage du système, sans permission). Juste en dessous, « Vider », qui passe au rouge au survol, retire tous les éléments d'un coup (les fichiers eux-mêmes ne sont pas supprimés).
- **Actions rapides sur les images** (clic droit sur une image de l'étagère) : copier l'image, la convertir en JPEG ou en PNG, ou la réduire de moitié. La nouvelle image est créée à côté de l'originale (dans le dossier temporaire si ce dossier est en lecture seule), sans jamais écraser un fichier, puis ajoutée à l'étagère. L'original n'est pas modifié.
- **Dernière capture d'écran** (rubrique Étagère, désactivée par défaut) : chaque nouvelle capture arrive sur l'étagère, avec sa miniature dans l'île. Notchlet surveille le dossier des captures (celui choisi dans l'app Capture d'écran, sinon le Bureau) et reconnaît une capture à la marque que macOS y pose. macOS demande l'accès à ce dossier.
- **Téléchargements en cours** (rubrique Étagère) : la progression d'un fichier téléchargé par Safari ou Chrome dans Téléchargements s'affiche dans l'île fermée (anneau et pourcentage, à côté de la musique en mode Duo), puis son nom à la fin. Notchlet lit la progression que le navigateur annonce au système, la même que dessine le Finder, sans lire les fichiers.
- **Français et anglais** : l'app suit la langue du Mac (anglais pour toute autre langue). On peut choisir la langue de Notchlet seule dans Réglages Système > Général > Langue et région > Applications.
- **Pipette** (menu de la pilule dans la barre des menus, « Prendre une couleur ») : la loupe de macOS prend une couleur n'importe où à l'écran. Son code (par exemple `#FFB000`) est copié, et l'île l'affiche avec un aperçu. Sans permission.
- **Écran de bienvenue** au premier lancement : il présente l'app et active une à une les fonctions qui demandent une permission (HUD, Bluetooth, calendrier, météo), avec la raison de chaque demande.
- L'icône du Dock ouvre les réglages, et la pilule de la barre des menus donne accès aux réglages, à la pipette, et permet de quitter l'app.
- **Afficher dans le Dock** (Réglages > Général) : retire l'icône du Dock. Notchlet reste joignable par la barre des menus.
- **Icône de la barre des menus** (Réglages > Général) : un symbole au choix (pilule, note, étincelles, éclair, étoile, cœur), ou un texte ou un emoji de 12 caractères au plus. Sans permission.

## Réglages

Ouvre-les depuis l'icône de la barre des menus, avec **Réglages…**.

- **Général** : lancement à l'ouverture de session (macOS peut demander ton accord dans Réglages Système > Général > Ouverture ; active-le depuis la copie de l'app que tu gardes, de préférence dans Applications), activité au repos et fond transparent au repos, apparence de l'île ouverte (Noir, Couleur au choix, Néon avec un bord lumineux, Multicolore avec un arc-en-ciel qui tourne sur le bord, ou Verre qui laisse deviner ce qu'il y a derrière : sous macOS 26 et plus, le fond et les boutons de l'île passent en Liquid Glass, avec la réfraction et les reflets de macOS, et un curseur règle l'opacité du voile sombre ; la couleur peut suivre la pochette, et le haut reste noir autour de l'encoche) (seuls la pochette, l'égaliseur ou le HUD restent visibles tant que le curseur n'est pas sur l'île), **couleur d'accent** des boutons de l'île ouverte, des curseurs, des interrupteurs et des contours (Ambre par défaut, Bleu, Vert, Rose, Violet, ou n'importe quelle couleur du nuancier ; sans permission), ouverture au survol et son délai, **raccourci clavier** pour ouvrir ou fermer l'île (aucun par défaut, ou ⌃⌥N, ⌥⌘N, ⌃⌥Espace ; aucune permission, et l'île ouverte au clavier se referme comme au survol dès que la souris est passée dessus), **raccourcis des pages** (désactivés par défaut : ⌃⌥E ouvre l'étagère, ⌃⌥V le presse-papiers s'il fait partie des boutons de l'île, ⌃⌥T le minuteur ; le même raccourci referme l'île), retour haptique, masquage en plein écran (pour les apps qui occupent leur propre espace), choix de l'écran, **boutons de l'île ouverte** (deux au choix parmi calendrier, minuteur, étagère et presse-papiers ; dans la page du calendrier, les deux autres s'affichent en dessous ; par défaut le calendrier et l'étagère, car un troisième ne tiendrait pas à côté de l'encoche), gestes au trackpad, taille de l'encoche au repos, taille avec la musique (elle s'applique aussi au HUD et aux alertes) et taille de l'île ouverte. Les curseurs affichent la taille réelle en points, avec la taille par défaut au milieu et un bouton Rétablir. Chacune se règle avec des curseurs, ou à la souris : maintiens ⌥ (Option) et fais glisser un bord de l'île (côtés pour la largeur, haut ou bas pour la hauteur). Avec Option enfoncée au-dessus de l'île, un rebord apparaît dans son coin en bas à droite (en Liquid Glass sous macOS 26). Ce geste ne demande aucune permission. Le contenu de l'île suit sa taille : rognée, il rétrécit au lieu d'être coupé ; agrandie, il grandit ou s'étire.
- **Batterie** : alertes de charge et de batterie faible, seuil de 5 à 50 % (20 % par défaut), son, durée d'affichage, masquage du pourcentage.
- **Appareils** : alerte de connexion Bluetooth et sa durée.
- **Luminosité** et **Volume** : remplacement du HUD de macOS, durée, style de barre (blanc, couleur d'accent, lumineux), pourcentage, vitesse d'animation, et sortie audio pour le volume.
- **Lecture en cours** : paroles synchronisées, style de couleur et fond animé, bouton à gauche des commandes, aperçu rapide et sa durée.
- **Calendrier** : affichage des événements, rappel avec son délai de 1 à 30 minutes (10 par défaut), sa durée et son son, carillon horaire, choix des calendriers.
- **Concentration**, **Appels**, **Météo** et **Étagère** : activation de chaque fonction.
- **Widgets** : pochette floutée en fond et paroles du widget « Lecture en cours ».
- **À propos** : version, liens vers le projet et vers le site de l'auteur (skrim.dev).

## Permissions

| Permission | Pourquoi | Où la gérer |
|---|---|---|
| Automatisation | Lire la pochette et la position, et contrôler Spotify, Musique ou la vidéo du navigateur | Réglages Système > Confidentialité et sécurité > Automatisation |
| Accessibilité | Intercepter les touches de volume et de luminosité pour le HUD, lire les bannières d'appel entrant, liker un titre dans Spotify | Réglages Système > Confidentialité et sécurité > Accessibilité (sous macOS 27 : « Ignorer les protections du système et des apps », option « Ignorer les protections système ») |
| Bluetooth | Détecter la connexion des appareils | Réglages Système > Confidentialité et sécurité > Bluetooth |
| Calendriers | Lire les prochains événements (aucune modification, rien n'est enregistré ni envoyé) | Réglages Système > Confidentialité et sécurité > Calendriers |
| Localisation | Connaître la météo locale | Réglages Système > Confidentialité et sécurité > Service de localisation |
| Capture audio | Mesurer le niveau du son pour l'onde sonore (rien n'est enregistré ni envoyé) | Réglages Système > Confidentialité et sécurité |
| Dossier des captures (Bureau par défaut) | Ajouter chaque nouvelle capture d'écran à l'étagère | Réglages Système > Confidentialité et sécurité > Fichiers et dossiers |
| Accès complet au disque | Lire le mode de concentration actif. Cette permission couvre tous tes fichiers, mais Notchlet ne lit que deux fichiers de réglages de macOS | Réglages Système > Confidentialité et sécurité > Accès complet au disque |

L'Automatisation est demandée dès le premier morceau détecté. Sans elle, l'île affiche l'icône de l'app au lieu de la pochette, sans barre de progression, et les boutons restent sans effet.

Toutes ces fonctions sont désactivées par défaut, et leur interrupteur ne paraît activé que si macOS a bien accordé l'accès : après une mise à jour ou un refus, il repasse à désactivé, et l'activer de nouveau redemande l'autorisation. L'Accessibilité n'est demandée que lorsque tu actives un HUD ou les appels entrants, ou au premier like dans Spotify, le Bluetooth lorsque tu actives la rubrique Appareils, et les Calendriers lorsque tu actives leur rubrique. « Rejoindre » n'ouvre que des liens HTTPS vers les quatre services cités. La Localisation et la capture audio ne sont demandées que lorsque tu actives la météo ou l'onde sonore, et l'Automatisation des navigateurs que lorsque tu actives leurs vidéos.

**Service tiers :** une fois la météo activée, ta position, arrondie à environ 1 km, est envoyée à [Open-Meteo](https://open-meteo.com) toutes les 30 minutes et à chaque réveil du Mac. La batterie des appareils vient de l'outil système `system_profiler`, sans API privée, mais son format n'est pas documenté. Les gestes et les alertes de batterie ne demandent aucune permission.

**API privée :** le HUD de luminosité utilise DisplayServices, une API non documentée d'Apple (voir `Sources/Notchlet/Private`). Si une mise à jour de macOS la retire, ces touches reviennent à macOS. Pour Spotify, la pochette est téléchargée depuis l'adresse HTTPS fournie par l'app.

## Lancer le projet

Il faut macOS 13 ou plus récent pour lancer l'app, et Xcode 16 ou plus récent pour la compiler (le projet est en Swift 6).

1. Ouvre `Notchlet.xcodeproj` dans Xcode.
2. Choisis le schéma `Notchlet` > `My Mac`, puis ⌘R.

Les tests tournent aussi sur GitHub à chaque push et à chaque pull request (`.github/workflows/tests.yml`, onglet Actions du dépôt).

Pour lancer les tests : ⌘U dans Xcode, ou dans le Terminal :

```bash
xcodebuild test -project Notchlet.xcodeproj -scheme Notchlet -destination 'platform=macOS'
```

`SnapshotTests` dessine l'île dans plusieurs états et compare chaque image à sa référence dans `Tests/NotchletTests/Snapshots/` (une par langue du Mac). Une référence absente est enregistrée au premier passage et le test est alors ignoré. Après un changement voulu de l'interface, supprime les images concernées et relance les tests ; regarde-les avant de les committer.

Le projet compile sans compte Apple, avec une signature ad hoc, mais macOS peut alors redemander l'Accessibilité après chaque compilation. Pour l'éviter, signe avec ton certificat en suivant les indications de `Config/Signing.xcconfig`.

## Organisation du code

| Dossier | Rôle |
|---|---|
| `Sources/Notchlet/App` | Démarrage, barre des menus, clés de réglages |
| `Sources/Notchlet/Window` | Fenêtre transparente, survol, taille de l'encoche |
| `Sources/Notchlet/Island` | État, forme et interface de l'île |
| `Sources/Notchlet/Activities` | Protocole `Activity` et activités affichées dans l'île |
| `Sources/Notchlet/Managers` | Accès au système : musique, batterie, HUD, sortie audio, Bluetooth, lancement à l'ouverture de session |
| `Sources/Notchlet/Private` | Code qui dépend d'API privées d'Apple |
| `Sources/Notchlet/SettingsUI` | Fenêtre et onglets de réglages |
| `Sources/NotchletWidget` | Widgets de bureau « Lecture en cours », « Minuteur » et « Étagère » (cible à part, dans le bac à sable) |
| `Tests/NotchletTests` | Tests unitaires |

Une activité brève (HUD, alerte) remplace l'activité de fond quelques secondes, puis celle-ci revient.

Les textes sont écrits en français dans le code ; leurs traductions anglaises sont dans `scripts/translations_en.py`, qui génère `Localizable.xcstrings` et `InfoPlist.xcstrings`. Après avoir ajouté un texte, ajoute sa traduction et relance `python3 scripts/translations_en.py` : le test `LocalizationTests` échoue tant qu'un texte du catalogue n'est pas traduit.

## Construire le paquet

```bash
./scripts/build-release.sh
```

Le script crée `build/Notchlet-x.y.z.zip` et vérifie l'identifiant, les architectures et la signature ad hoc.

**Publication automatique** (`.github/workflows/release.yml`) : après avoir changé `MARKETING_VERSION` et poussé le commit, pousse un tag annoté. GitHub lance les tests, construit le zip avec ce script et crée la release ; le message du tag devient ses notes, suivies de l'installation et de l'empreinte SHA-256. Un tag avec un tiret (`v1.2.0-beta1`) donne une pré-version. Le tag doit correspondre à la version du projet, sinon rien n'est publié.

```bash
git tag -a v1.2.0 -m "Nouveautés de la version"
git push origin v1.2.0
```

## Version Windows

Le dossier [`windows/`](windows/) contient une réécriture en C# / WPF pour Windows 10 et 11 :
musique, heure, batterie et alertes, ouverture au survol. Voir [windows/README.md](windows/README.md).

## Licence

Notchlet est distribué sous [licence MIT](LICENSE).
