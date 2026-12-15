"""Traductions anglaises de Notchlet.

Génère `Sources/Notchlet/Localizable.xcstrings` (textes de l'app) et
`Sources/Notchlet/InfoPlist.xcstrings` (textes des demandes de permission).
Les clés sont les textes français écrits dans le code. Après avoir ajouté un texte dans
l'app, ajoute sa traduction ici, puis lance : python3 scripts/translations_en.py
Le test `LocalizationTests` signale tout texte de l'interface resté sans traduction.
"""
import json
import os

APP = {
    "%@, %@": "%@, %@",
    "%@, ouvrir Calendrier": "%@, open Calendar",
    "%@, toute la journée": "%@, all day",
    "%lld": "%lld",
    "%lld min": "%lld min",
    "%lld%%": "%lld%%",
    "+1 min": "+1 min",
    "Accepter": "Accept",
    "Activer l'étagère de fichiers": "Enable the file shelf",
    "Activités": "Activities",
    "Afficher dans le Finder": "Show in Finder",
    "Afficher l'étagère": "Show the shelf",
    "Afficher la musique": "Show music",
    "Afficher la météo dans l'île": "Show the weather in the island",
    "Afficher la sortie audio": "Show the audio output",
    "Afficher le calendrier": "Show the calendar",
    "Afficher le minuteur": "Show the timer",
    "Afficher le pourcentage": "Show the percentage",
    "Afficher les appels entrants": "Show incoming calls",
    "Afficher les téléchargements en cours": "Show downloads in progress",
    "Afficher les vidéos YouTube, Twitch…": "Show YouTube, Twitch… videos",
    "Afficher les événements dans l'île": "Show events in the island",
    "Ajoute Notchlet dans Réglages Système > Confidentialité et sécurité > Accès complet au disque, puis relance l'app.":
        "Add Notchlet in System Settings > Privacy & Security > Full Disk Access, then restart the app.",
    "Ajouter les captures d'écran": "Add screenshots",
    "Alerter au branchement du chargeur": "Alert when the charger is plugged in",
    "Alerter quand la batterie est faible": "Alert when the battery is low",
    "Aléatoire": "Shuffle",
    "Aperçu rapide": "Quick peek",
    "Appareil Bluetooth": "Bluetooth device",
    "Appareils": "Devices",
    "Apparence de l'île ouverte": "Open island appearance",
    "Appel en cours": "Call in progress",
    "Appel entrant": "Incoming call",
    "Appels": "Calls",
    "Arrêter le minuteur": "Stop the timer",
    "Au repos": "Idle",
    "Automatique": "Automatic",
    "Autorise Notchlet dans Réglages Système > Confidentialité et sécurité > Accessibilité.":
        "Allow Notchlet in System Settings > Privacy & Security > Accessibility.",
    "Autorise Notchlet dans Réglages Système > Confidentialité et sécurité > Bluetooth.":
        "Allow Notchlet in System Settings > Privacy & Security > Bluetooth.",
    "Autorise Notchlet dans Réglages Système > Confidentialité et sécurité > Calendriers.":
        "Allow Notchlet in System Settings > Privacy & Security > Calendars.",
    "Autorise Notchlet dans Réglages Système > Confidentialité et sécurité > Service de localisation.":
        "Allow Notchlet in System Settings > Privacy & Security > Location Services.",
    "Balayer pour changer de morceau": "Swipe to change track",
    "Balayer pour ouvrir ou fermer": "Swipe to open or close",
    "Batterie": "Battery",
    "Batterie %lld %%": "Battery %lld%%",
    "Batterie %lld %%, en charge": "Battery %lld%%, charging",
    "Blanc": "White",
    "Bouton à gauche des commandes": "Button left of the controls",
    "Brouillard": "Fog",
    "Bruine": "Drizzle",
    "Calendrier": "Calendar",
    "Calendriers": "Calendars",
    "Capture ajoutée à l'étagère": "Screenshot added to the shelf",
    "Captures d'écran : chaque nouvelle capture arrive sur l'étagère. macOS te demandera l'accès au dossier des captures (le Bureau par défaut).":
        "Screenshots: each new screenshot lands on the shelf. macOS will ask you for access to the screenshots folder (the Desktop by default).",
    "Carillon": "Chime",
    "Chrome, Brave, Edge, Vivaldi et Safari. macOS demande d'autoriser Notchlet à contrôler le navigateur. Il faut aussi, une fois, autoriser le JavaScript : dans Chrome, menu Présentation > Développeur > Autoriser JavaScript à partir des événements Apple ; dans Safari, Réglages > Avancées > Afficher les fonctionnalités pour les développeurs, puis menu Développement > Autoriser JavaScript à partir des événements Apple. Les boutons ⏪ et ⏩ reculent ou avancent de 10 secondes.":
        "Chrome, Brave, Edge, Vivaldi and Safari. macOS asks you to allow Notchlet to control the browser. You also need to allow JavaScript once: in Chrome, View menu > Developer > Allow JavaScript from Apple Events; in Safari, Settings > Advanced > Show features for web developers, then Develop menu > Allow JavaScript from Apple Events. The ⏪ and ⏩ buttons skip back or forward 10 seconds.",
    "Ciel dégagé": "Clear sky",
    "Coloré": "Colored",
    "Comportement": "Behavior",
    "Concentration": "Focus",
    "Concentration désactivée": "Focus off",
    "Couleur": "Color",
    "Couleur d'accent": "Accent color",
    "Couper le micro": "Mute the microphone",
    "Couvert": "Overcast",
    "Demain": "Tomorrow",
    "Douce": "Smooth",
    "Durée d'affichage": "Display duration",
    "Durée de l'aperçu": "Peek duration",
    "Dégradé": "Gradient",
    "Délai de survol": "Hover delay",
    "Délai du rappel": "Reminder lead time",
    "Démarrage": "Startup",
    "Démarrer": "Start",
    "Dépose des fichiers, du texte ou un lien": "Drop files, text or a link",
    "En cours": "Now",
    "Favoris": "Favorite",
    "Favoris marque le morceau en favori dans Musique. Avec Spotify, Notchlet passe Spotify au premier plan un instant et simule son raccourci ⌥⇧B, qui ajoute le titre aux Titres likés, ou l'en retire s'il y est déjà. Cela demande la permission Accessibilité, et peut cesser de marcher si Spotify change ce raccourci.":
        "Favorite marks the track as a favorite in Music. With Spotify, Notchlet briefly brings Spotify to the front and simulates its ⌥⇧B shortcut, which adds the track to Liked Songs, or removes it if it is already there. This needs the Accessibility permission, and may stop working if Spotify changes this shortcut.",
    "Fenêtre": "Window",
    "Fermer": "Close",
    "Fermer l'étagère": "Close the shelf",
    "Fermer le minuteur": "Close the timer",
    "Fonction fragile : Apple ne fournit pas d'API pour connaître le mode actif. L'Accès complet au disque donne à Notchlet un accès à tous tes fichiers, même s'il ne lit que deux fichiers de réglages de macOS. Une concentration programmée peut ne pas être détectée, et une mise à jour de macOS peut casser cette fonction.":
        "Fragile feature: Apple provides no API to know the active Focus. Full Disk Access gives Notchlet access to all your files, even though it only reads two macOS settings files. A scheduled Focus may not be detected, and a macOS update may break this feature.",
    "Fonction fragile : macOS ne donne pas accès aux appels. L'app lit les bannières de notification à l'écran chaque seconde, et ne retient que celles qui ont des boutons Accepter et Refuser. Une mise à jour de macOS peut la casser. Rien n'est enregistré.":
        "Fragile feature: macOS gives no access to calls. The app reads the notification banners on screen every second, and only keeps those with Accept and Decline buttons. A macOS update may break it. Nothing is recorded.",
    "Fond transparent : sans le curseur dessus, seuls la pochette, l'égaliseur ou le HUD restent visibles autour de l'encoche. Mode Duo : quand deux activités tournent en même temps (musique, minuteur, appel), elles se partagent l'île fermée, une de chaque côté de l'encoche.":
        "Transparent background: without the pointer over it, only the artwork, the equalizer or the HUD stay visible around the notch. Duo mode: when two activities run at the same time (music, timer, call), they share the closed island, one on each side of the notch.",
    "Fond transparent au repos": "Transparent background when idle",
    "Gestes au trackpad": "Trackpad gestures",
    "Glisse un fichier vers l'encoche pour le déposer. Double-clique dessus pour l'ouvrir, ou fais-le glisser ailleurs. Clic droit : ouvrir, afficher dans le Finder, partager (AirDrop, Messages, Mail…) ou retirer. L'étagère garde de simples raccourcis jusqu'à la fermeture de l'app : tes fichiers ne sont ni copiés, ni déplacés, ni supprimés.":
        "Drag a file to the notch to drop it. Double-click it to open it, or drag it somewhere else. Right-click: open, show in Finder, share (AirDrop, Messages, Mail…) or remove. The shelf keeps simple shortcuts until the app quits: your files are never copied, moved or deleted.",
    "Général": "General",
    "Hauteur": "Height",
    "Impossible de joindre GitHub": "Can't reach GitHub",
    "Installer et relancer": "Install and Relaunch",
    "Installation…": "Installing…",
    "Installation impossible, rien n'a été modifié": "Couldn't install, nothing was changed",
    "Instantanée": "Instant",
    "Jouer un son": "Play a sound",
    "L'île s'allume quand une app utilise le micro depuis quelques secondes, avec la durée et un bouton pour couper le micro. L'app ne sait pas s'il s'agit vraiment d'un appel : une dictée ou un enregistrement l'activent aussi. Le son du micro n'est jamais écouté.":
        "The island lights up when an app has been using the microphone for a few seconds, with the duration and a button to mute the microphone. The app can't tell whether it really is a call: dictation or a recording trigger it too. The microphone sound is never listened to.",
    "La luminosité repose sur une API privée d'Apple. Si elle cesse de fonctionner, macOS reprend la main sur ces touches.":
        "Brightness relies on a private Apple API. If it stops working, macOS takes these keys back.",
    "La progression des fichiers téléchargés par Safari ou Chrome dans le dossier Téléchargements s'affiche dans l'île fermée, puis le nom du fichier à la fin. Notchlet lit seulement la progression annoncée par le navigateur, pas le contenu des fichiers.":
        "The progress of files downloaded by Safari or Chrome to the Downloads folder shows in the closed island, then the file name when done. Notchlet only reads the progress announced by the browser, not the content of the files.",
    "Au milieu du curseur, l'île garde sa taille par défaut. Le réglage avec la musique s'applique aussi au HUD et aux alertes, qui ont chacun leur propre largeur. Tu peux aussi régler à la souris : maintiens ⌥ (Option) et fais glisser un bord de l'île, sur les côtés pour la largeur, vers le bas ou le haut pour la hauteur. Le réglage modifié dépend de l'état de l'île à ce moment-là.":
        "In the middle of the slider, the island keeps its default size. The music setting also applies to the HUD and alerts, which each have their own width. You can also adjust with the mouse: hold ⌥ (Option) and drag an edge of the island, on the sides for the width, down or up for the height. The setting changed depends on the island's state at that moment.",
    "Lance Spotify ou Musique": "Open Spotify or Music",
    "Lancer à l'ouverture de session": "Launch at login",
    "Largeur": "Width",
    "Le bouton ⏲ de l'île ouverte affiche des durées toutes prêtes et une durée au choix. Pendant le décompte, le temps restant s'affiche dans l'île fermée, à côté de la musique en mode Duo. Pour afficher ce bouton, choisis-le dans Général > Boutons de l'île ouverte.":
        "The ⏲ button in the open island shows ready-made durations and a custom one. During the countdown, the time left shows in the closed island, next to the music in Duo mode. To show this button, choose it in General > Open Island Buttons.",
    "Le haut de l'île reste noir autour de l'encoche. « Verre » laisse deviner ce qu'il y a derrière l'île ; « Multicolore » fait tourner un arc-en-ciel sur le bord, fixe si « Réduire les animations » est activé dans Réglages Système > Accessibilité.":
        "The top of the island stays black around the notch. “Glass” lets you see what is behind the island; “Rainbow” spins a rainbow around the edge, still if “Reduce motion” is on in System Settings > Accessibility.",
    "Lecture en cours": "Now Playing",
    "Lire le code source": "Read the source code",
    "Lumineux": "Glow",
    "Luminosité": "Brightness",
    "Masquer Notchlet": "Hide Notchlet",
    "Masquer l'île en plein écran": "Hide the island in full screen",
    "Masquer le pourcentage": "Hide the percentage",
    "Mettre en pause": "Pause",
    "Minuteur": "Timer",
    "Minuteur de %lld minutes": "%lld-minute timer",
    "Mises à jour": "Updates",
    "Mode Duo": "Duo mode",
    "Mode actif": "Active mode",
    "Monochrome": "Monochrome",
    "Mouvement inversé": "Natural movement",
    "Multicolore": "Rainbow",
    "Musique": "Music",
    "Météo": "Weather",
    "Météo indisponible pour le moment.": "Weather unavailable for now.",
    "Neige": "Snow",
    "Noir": "Black",
    "Notchlet consulte la liste publique des versions sur GitHub, sans rien envoyer d'autre. « Installer et relancer » télécharge le zip de la version, vérifie son empreinte et sa signature, remplace l'app puis la relance. macOS peut ensuite redemander les permissions déjà accordées, comme l'Accessibilité. Si l'app ne peut pas se remplacer elle-même (dossier protégé, copie lancée depuis le zip), « Télécharger » ouvre la page de la version.":
        "Notchlet reads the public list of releases on GitHub and sends nothing else. \u201cInstall and Relaunch\u201d downloads the release zip, checks its checksum and signature, replaces the app and relaunches it. macOS may then ask again for permissions you already granted, such as Accessibility. If the app can't replace itself (protected folder, copy run from the zip), \u201cDownload\u201d opens the release page.",
    "Notchlet est à jour": "Notchlet is up to date",
    "Notifications": "Notifications",
    "Nouvelle version de Notchlet": "New version of Notchlet",
    "Nécessite macOS 14.2 ou plus récent. L'égaliseur animé reste affiché.":
        "Requires macOS 14.2 or later. The animated equalizer stays visible.",
    "Néon": "Neon",
    "Onde sonore": "Sound wave",
    "Orage": "Thunderstorm",
    "Ouvrir": "Open",
    "Ouvrir Calendrier": "Open Calendar",
    "Ouvrir Musique": "Open Music",
    "Ouvrir Météo": "Open Weather",
    "Ouvrir Réglages Système": "Open System Settings",
    "Ouvrir Spotify": "Open Spotify",
    "Ouvrir au survol": "Open on hover",
    "Ouvrir l'île quand le morceau change": "Open the island when the track changes",
    "Ouvrir le navigateur": "Open the browser",
    "Partiellement nuageux": "Partly cloudy",
    "Pas encore vérifié": "Not checked yet",
    "Pluie": "Rain",
    "Pochette": "Artwork",
    "Position indisponible pour le moment.": "Location unavailable for now.",
    "Pour des écouteurs, l'île affiche le niveau le plus faible des deux.":
        "For earbuds, the island shows the lower level of the two.",
    "Prendre la couleur de la pochette": "Use the artwork color",
    "Quitter Notchlet": "Quit Notchlet",
    "Rapide": "Fast",
    "Rappeler avant un événement": "Remind before an event",
    "Rappels": "Reminders",
    "Rechercher": "Check",
    "Rechercher au lancement": "Check at launch",
    "Recherche…": "Checking…",
    "Refuser": "Decline",
    "Rejoindre": "Join",
    "Remplacer le HUD de luminosité": "Replace the brightness HUD",
    "Remplacer le HUD de volume": "Replace the volume HUD",
    "Reprendre": "Resume",
    "Retirer %@ de l'étagère": "Remove %@ from the shelf",
    "Retirer de l'étagère": "Remove from the shelf",
    "Retour haptique": "Haptic feedback",
    "Rien": "Nothing",
    "Réactiver le micro": "Unmute the microphone",
    "Réduire": "Minimize",
    "Réglages de Notchlet": "Notchlet Settings",
    "Réglages…": "Settings…",
    "Répétition": "Repeat",
    "Sans titre": "Untitled",
    "Seuil de batterie faible": "Low battery threshold",
    "Signaler la connexion des appareils": "Announce device connections",
    "Signaler les modes de concentration": "Announce Focus modes",
    "Signaler un appel en cours": "Announce a call in progress",
    "Signaler un problème ou proposer une idée": "Report a problem or suggest an idea",
    "Site de l'auteur · skrim.dev": "Author's website · skrim.dev",
    "Son à la fin": "Sound at the end",
    "Sonner à chaque heure": "Chime every hour",
    "Style de couleur": "Color style",
    "Suivre le son réel du Mac": "Follow the Mac's actual sound",
    "Ta position, arrondie à environ 1 km, est envoyée au service gratuit Open-Meteo toutes les 30 minutes. La météo s'affiche dans l'île ouverte quand aucune musique ne joue.":
        "Your location, rounded to about 1 km, is sent to the free Open-Meteo service every 30 minutes. The weather shows in the open island when no music is playing.",
    "Taille avec la musique": "Size with music",
    "Par défaut : %.0f × %.0f pt": "Default: %.0f × %.0f pt",
    "Rétablir": "Reset",
    "Boutons de l'île ouverte": "Open Island Buttons",
    "Deux boutons au plus : à côté de l'encoche, la place manque pour un troisième. Le calendrier n'apparaît que pendant la musique, quand un événement approche. Avec le presse-papiers, Notchlet garde en mémoire les cinq derniers textes copiés, jamais ceux qu'un gestionnaire de mots de passe marque comme secrets, et les oublie à la fermeture.": "Two buttons at most: next to the notch, there's no room for a third. The calendar only appears while music plays, when an event is coming up. With the clipboard, Notchlet remembers the last five texts you copied, never those a password manager marks as secret, and forgets them when it quits.",
    "Raccourci clavier": "Keyboard shortcut",
    "Raccourcis des pages": "Page shortcuts",
    "Raccourcis des pages : ⌃⌥E ouvre l'étagère, ⌃⌥V le presse-papiers (s'il fait partie des boutons de l'île) et ⌃⌥T le minuteur. Le même raccourci referme l'île. Aucune permission n'est demandée.": "Page shortcuts: ⌃⌥E opens the shelf, ⌃⌥V the clipboard (if it's one of the island's buttons) and ⌃⌥T the timer. The same shortcut closes the island. No permission is needed.",
    "Copié": "Copied",
    "Aucun": "None",
    "⌃⌥Espace": "⌃⌥Space",
    "Presse-papiers": "Clipboard",
    "Copie du texte : il apparaîtra ici": "Copy some text: it will show up here",
    "Copier": "Copy",
    "Retirer de la liste": "Remove from the list",
    "Fermer le presse-papiers": "Close the clipboard",
    "Afficher le presse-papiers": "Show the clipboard",
    "Nouveautés de la %@": "What's new in %@",
    "Fermer les nouveautés": "Close what's new",
    "Tout lire sur GitHub": "Read it all on GitHub",
    "Taille de l'encoche au repos": "Idle notch size",
    "Taille de l'île ouverte": "Open island size",
    "Terminé": "Done",
    "Titre inconnu": "Unknown title",
    "Toute la journée": "All day",
    "Téléchargement : %lld %%": "Download: %lld%%",
    "Téléchargements": "Downloads",
    "Télécharger": "Download",
    "Téléchargé": "Downloaded",
    "Une minute de moins": "One minute less",
    "Une minute de plus": "One minute more",
    "Verre": "Glass",
    "Version": "Version",
    "Version %@ disponible": "Version %@ available",
    "Vidéos du navigateur": "Browser videos",
    "Voir les versions publiées": "See published releases",
    "Volume": "Volume",
    "macOS attend ton accord.": "macOS is waiting for your approval.",
    "macOS demande la permission de capturer l'audio, et signale la capture pendant la lecture. Seul le niveau du son est calculé : rien n'est enregistré ni envoyé. Si l'onde reste plate, autorise Notchlet dans Réglages Système > Confidentialité et sécurité.":
        "macOS asks for permission to capture audio, and shows the capture indicator during playback. Only the sound level is computed: nothing is recorded or sent. If the wave stays flat, allow Notchlet in System Settings > Privacy & Security.",
    "À propos": "About",
    "Écran": "Display",
    "Écran débranché": "Display disconnected",
    "Étagère": "Shelf",
    # Pipette, sortie audio, actions rapides, écran de bienvenue
    "%@ copié": "%@ copied",
    "Prendre une couleur": "Pick a Color",
    "Sortie audio": "Audio Output",
    "Actions rapides": "Quick Actions",
    "Copier l'image": "Copy Image",
    "Convertir en JPEG": "Convert to JPEG",
    "Convertir en PNG": "Convert to PNG",
    "Réduire de moitié": "Shrink by Half",
    "Bienvenue dans Notchlet": "Welcome to Notchlet",
    "Survole l'encoche pour ouvrir l'île. La musique, la batterie et l'étagère marchent déjà, sans permission.": "Hover over the notch to open the island. Music, battery and the shelf already work, with no permission.",
    "Fonctions qui demandent une permission": "Features That Need a Permission",
    "HUD du volume et de la luminosité": "Volume and brightness HUD",
    "Accessibilité : pour reconnaître les touches de volume et de luminosité.": "Accessibility: to recognize the volume and brightness keys.",
    "Connexion des AirPods et appareils Bluetooth": "AirPods and Bluetooth device connections",
    "Bluetooth : pour savoir quand un appareil se connecte, et son niveau de batterie.": "Bluetooth: to know when a device connects, and its battery level.",
    "Prochains événements": "Upcoming events",
    "Calendriers : pour afficher tes rendez-vous et le bouton « Rejoindre ».": "Calendars: to show your events and the Join button.",
    "Localisation : ta position est arrondie à environ 1 km avant d'être envoyée à Open-Meteo.": "Location: your position is rounded to about 1 km before being sent to Open-Meteo.",
    "Si tu refuses une demande, tu pourras l'accorder plus tard dans Réglages Système > Confidentialité et sécurité.": "If you decline a request, you can grant it later in System Settings > Privacy & Security.",
    "Plus de réglages…": "More Settings…",
    "Commencer": "Get Started",
}

# Clés de l'Info.plist : textes des demandes de permission affichées par macOS.
INFO_PLIST = {
    "NSAppleEventsUsageDescription": (
        "Notchlet contrôle la lecture de Spotify et de Musique depuis l'île.",
        "Notchlet controls Spotify and Music playback from the island."),
    "NSBluetoothAlwaysUsageDescription": (
        "Notchlet affiche dans l'île les appareils Bluetooth qui se connectent, avec leur batterie.",
        "Notchlet shows Bluetooth devices that connect in the island, with their battery."),
    "NSCalendarsFullAccessUsageDescription": (
        "Notchlet affiche tes prochains événements et te les rappelle dans l'île.",
        "Notchlet shows your upcoming events and reminds you of them in the island."),
    "NSCalendarsUsageDescription": (
        "Notchlet affiche tes prochains événements et te les rappelle dans l'île.",
        "Notchlet shows your upcoming events and reminds you of them in the island."),
    "NSLocationUsageDescription": (
        "Notchlet affiche la météo de l'endroit où tu te trouves.",
        "Notchlet shows the weather where you are."),
    "NSLocationWhenInUseUsageDescription": (
        "Notchlet affiche la météo de l'endroit où tu te trouves.",
        "Notchlet shows the weather where you are."),
    "NSAudioCaptureUsageDescription": (
        "Notchlet mesure le niveau du son pour animer l'onde sonore. Rien n'est enregistré ni envoyé.",
        "Notchlet measures the sound level to animate the sound wave. Nothing is recorded or sent."),
}


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


def write(path, strings):
    catalog = {"sourceLanguage": "fr", "strings": strings, "version": "1.0"}
    with open(path, "w", encoding="utf-8") as f:
        json.dump(catalog, f, ensure_ascii=False, indent=2, sort_keys=True)
        f.write("\n")


root = os.path.join(os.path.dirname(__file__), "..", "Sources", "Notchlet")
write(os.path.join(root, "Localizable.xcstrings"),
      # Le français est écrit aussi : l'anglais sert de langue de repli (DEVELOPMENT_LANGUAGE),
      # et sans sa propre table, un Mac en français risquerait de tomber sur l'anglais.
      {key: {"localizations": {"fr": unit(key), "en": unit(en)}} for key, en in APP.items()})
write(os.path.join(root, "InfoPlist.xcstrings"),
      {key: {"localizations": {"fr": unit(fr), "en": unit(en)}} for key, (fr, en) in INFO_PLIST.items()})
print(f"{len(APP)} textes, {len(INFO_PLIST)} permissions")
