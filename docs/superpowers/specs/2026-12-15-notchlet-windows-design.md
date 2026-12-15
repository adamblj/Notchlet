# Notchlet pour Windows : conception

## Intention

Avoir sur un PC Windows l'équivalent de Notchlet : une « Dynamic Island » noire en haut
de l'écran qui montre la musique, la batterie, le volume, les événements du calendrier
de l'iPhone, et s'ouvre au survol. Même esprit et même design que la version Mac.

## Objectifs

- Une pilule noire flottante en haut au centre de l'écran principal (pas d'encoche sur PC).
- Les trois états de la version Mac : fermée, fermée avec activité (« ailes » de chaque
  côté), ouverte au survol. Animation ressort (réponse 0,42 s, amortissement 0,78).
- Même logique de file d'activités que `NotchViewModel` : activités brèves en file,
  activité de fond (musique) quand la file est vide, HUD affiché tout de suite.
- Calendrier de l'iPhone affiché dans l'île (jalon 2).

## Non-objectifs

- **Pas d'appels** (ni appels entrants ni indicateur d'appel en cours) : retirés à la
  demande.
- Pas de mode Concentration, pas de retour haptique.
- Pas de portage du code Swift : réécriture.

## Anti-objectifs

- Une île qui bloque les clics sur les fenêtres en dessous quand elle est fermée.
- Stocker le mot de passe Apple principal : seulement un mot de passe pour app, rangé dans
  le Gestionnaire d'identification de Windows.

## Contraintes

- Développé dans un conteneur Linux : le code compile mais ne peut être lancé et testé
  que sur le PC de l'utilisateur. La logique (file, minuteries, analyse du calendrier)
  doit donc être isolée de l'interface et couverte par des tests qui tournent sous Linux.
- Licence MIT du projet d'origine conservée.

## Approches envisagées

1. **C# / .NET 8 + WPF (choisie).** API Windows (médias, Bluetooth, notifications)
   accessibles directement, fenêtre transparente toujours au premier plan simple à faire,
   compile depuis Linux (`EnableWindowsTargeting`).
2. C# + WinUI 3 : plus moderne visuellement, mais fenêtres transparentes sans bordure
   pénibles, et outillage plus lourd.
3. Electron / Tauri : léger à écrire, mais accès aux API médias Windows indirect et
   consommation mémoire élevée pour une app qui tourne en permanence.

## Organisation

Dossier `windows/` à la racine du fork :

- `Notchlet.Core` (bibliothèque .NET 8, sans dépendance Windows) : modèle de l'île,
  file d'activités, minuterie de survol, règles d'alertes batterie, analyse iCalendar.
- `Notchlet.Core.Tests` (xUnit) : tests qui tournent sous Linux.
- `Notchlet.Windows` (WPF, `net8.0-windows10.0.19041.0`) : fenêtre, vues, et les
  services branchés sur Windows.

## Jalon 1

1. **Fenêtre-île** : sans bordure, transparente, toujours au premier plan, absente de la
   barre des tâches et d'Alt+Tab. Hors de la forme, les clics traversent. Survol pendant
   le délai réglable (0,2 s par défaut) → ouverture ; la souris s'éloigne → fermeture.
   Tailles reprises du Mac : ouverte 345 × 174, fermée 190 × 32 environ, ailes de 34
   de chaque côté (50 pour la batterie).
2. **Musique** via `GlobalSystemMediaTransportControlsSessionManager` (toute app qui
   publie ses médias : Spotify, navigateurs…). Fermée : pochette à gauche, égaliseur animé
   à droite. Ouverte : pochette, titre, artiste, progression cliquable, précédent /
   lecture-pause / suivant. Aperçu rapide de 2 s au changement de morceau.
3. **Sans musique** : heure, date, batterie dans l'île ouverte.
4. **Alertes batterie** : branchement du chargeur et passage sous 20 %, 3 s dans l'île.
5. **Réglages minimaux** : délai de survol, aperçu rapide, seuil batterie, lancement au
   démarrage (clé `Run` du registre). Icône dans la zone de notification avec
   « Réglages » et « Quitter ». Réglages en JSON dans `%AppData%\Notchlet`.

## Jalons suivants

- **Jalon 2, calendrier de l'iPhone.** Si les événements de l'iPhone sont sur iCloud :
  connexion CalDAV à `caldav.icloud.com` avec l'identifiant Apple et un mot de passe pour
  app (créé sur account.apple.com). Prochains événements dans l'île ouverte, rappel avant
  chaque événement, bouton « Rejoindre » (Meet, Teams, Zoom, Webex). Si le compte est
  Google ou Outlook, passer plutôt par leur API.
- Jalon 3 : HUD volume (lecture du volume ; masquer le HUD natif reste à tester).
- Jalon 4 : appareils Bluetooth, luminosité, étagère de fichiers, météo, carillon.

## Laissé au constructeur

Les détails visuels (polices Segoe UI Variable, couleurs exactes), l'implémentation de
l'animation ressort, la gestion de plusieurs écrans (écran principal par défaut).
