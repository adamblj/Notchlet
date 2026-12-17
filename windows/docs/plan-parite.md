# Plan de parité avec la version Mac de Sami

Portage retenu : **C# / WPF (`windows/`)**. Le portage Rust (`rust/`, plan
`docs/superpowers/plans/2026-12-16-notchlet-rust.md`) est abandonné.

Référence : `sami-krm/Notchlet`, branche `main`, v1.9.1 (17/12/2026).
Récupérer sa dernière version : `git fetch https://github.com/sami-krm/Notchlet.git main:refs/remotes/sami/main`.

Règle pour chaque étape : la fonction vient avec **tous** les réglages de Sami possibles sous
Windows (`Sources/Notchlet/SettingsUI/SettingsView.swift`), et le README Windows est mis à jour.
Une conversation par étape.

## Déjà fait (vérifié le 17/12/2026)

Île au repos, survol avec délai, redimensionnement par les coins, halo, masquage en plein écran ;
lecture en cours (pochette, égaliseur sur le son réel, progression, style de couleur, aperçu
rapide, logo et nom du site) ; volume et choix de la sortie audio ; heure, date et batterie sans
musique ; alertes de batterie ; minuteur ; glissement à deux doigts lecteur ↔ menu ; icône près de
l'horloge ; lancement au démarrage. Réglages Windows : Général, Lecture en cours, Minuteur, Batterie.

## Étapes

0. **Fusionner les commits récents de Sami** (sélecteur de jour du calendrier, « Vider » de
   l'étagère, règle du minuteur depuis 0). À faire au début de l'étape 1.
1. **Général : apparence.** Couleur d'accent choisie (préréglages + nuancier) qui teint boutons,
   curseurs, interrupteurs et contours ; style de l'île ouverte (noir, couleur, verre en acrylique
   Windows) avec couleur, « prendre la couleur de la pochette » et opacité du verre ; fond
   transparent au repos.
   *Existe déjà :* la couleur tirée de la pochette et le style de couleur de la musique.
2. **Général : comportement.** Ouvrir au survol oui/non ; raccourci clavier global et raccourcis
   des pages ; choix de l'écran ; interrupteur « masquer en plein écran » ; tailles au repos, avec
   la musique et île ouverte en curseurs ; gestes : mouvement inversé, balayer pour ouvrir/fermer,
   balayer pour changer de morceau ; choix de l'icône près de l'horloge (symbole, texte ou emoji).
   *Existe déjà :* le glissement à deux doigts lecteur ↔ menu (sans réglage).
3. **Lecture en cours : le reste.** Bouton à gauche des commandes ; fond animé pendant la lecture ;
   interrupteurs « vidéos du navigateur » et « suivre le son réel » ; paroles synchronisées (LRCLIB)
   avec leur avance.
4. **Batterie : le reste.** Durée d'affichage réglable (aujourd'hui fixe à 3 s), « jouer un son »,
   « masquer le pourcentage ».
5. **HUD volume et luminosité.** Notre HUD dans l'île : durée, pourcentage, sortie audio.
   Cacher le HUD natif de Windows 11 n'est pas fiable : les deux peuvent se superposer.
6. **Étagère, presse-papiers, téléchargements.** Boutons de l'île ouverte (page « Boutons ») ;
   glisser-déposer de fichiers, captures d'écran ajoutées, bouton « Vider » ; derniers textes
   copiés ; téléchargements en cours (dossier Téléchargements). Pipette de couleur en option.
7. **Météo.** Open-Meteo + position Windows ; affichage dans l'île.
8. **Calendrier.** Événements dans l'île, sélecteur de jour, rappels avant un événement, carillon
   à chaque heure. Pas d'EventKit : iCloud en CalDAV (mot de passe d'app) ou calendrier Outlook/Windows.
9. **Appareils Bluetooth.** Connexion signalée, batterie quand Windows la donne, durée d'affichage.
10. **Appel en cours et caméra.** Micro et caméra utilisés (registre `CapabilityAccessManager`).
11. **Au repos et Mode Duo.** Ce que l'île montre au repos (rien, musique, calendrier) ; deux
    activités en même temps.
12. **Mises à jour, À propos, Bienvenue, Nouveautés.** Versions sur GitHub, recherche au lancement,
    liens, écrans de présentation.

## Pas possible sous Windows

- **Retour haptique** : pas de trackpad à retour haptique.
- **Afficher dans le Dock** : pas de Dock ; l'icône près de l'horloge en tient lieu.
- **Widgets du bureau** : ceux de Windows 11 exigent une app MSIX avec fournisseur de widgets.
- **Appels entrants** : lire les notifications exige une app MSIX.
- **Modes de concentration** : pas d'API publique pour lire « Ne pas déranger ».
