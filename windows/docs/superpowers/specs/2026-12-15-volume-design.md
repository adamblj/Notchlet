# Volume et sortie audio dans l'île ouverte (Windows)

Première étape du portage vers Windows des fonctions de la version Mac (sami-krm/Notchlet,
`Sources/Notchlet/Island/MusicOpenView.swift`, `VolumeRow`). Validée par Adam le 15/12/2026.

## Pourquoi

Avoir sous Windows ce que la version Mac offre déjà : régler le son et choisir la sortie
(haut-parleurs, AirPods…) sans quitter l'île.

## Ce qu'on voit

- Île ouverte avec la musique : un bouton à droite de « suivant », icône de la sortie en cours
  (haut-parleur, ou casque si son nom évoque un casque, des écouteurs ou des AirPods). Les trois
  commandes de lecture restent centrées.
- Clic : l'île s'agrandit vers le bas, avec le ressort d'ouverture, et une ligne apparaît sous
  les commandes : petit haut-parleur, barre de volume, grand haut-parleur, bouton de sortie.
- La barre règle le volume pendant le glissement (clic ou glisser) et suit les touches de volume
  du clavier tant qu'elle est visible.
- Le bouton de sortie n'apparaît que s'il y a plus d'une sortie active ; il ouvre la liste des
  sorties, la sortie active cochée. Choisir une sortie en fait la sortie par défaut de Windows.
- Nouveau clic sur le bouton de volume, ou fermeture de l'île : la ligne se replie.

## Approches

- **Changer la sortie depuis l'île** (retenue) : interface `IPolicyConfig` de Windows, non
  documentée mais utilisée depuis Windows 7 par des apps comme EarTrumpet. Même geste que sur Mac.
  Risque : une mise à jour de Windows pourrait la casser ; l'île ne plante pas pour autant.
- Ouvrir le sélecteur de sortie de Windows : sûr, mais on quitte l'île.

## Comment

- Volume : `IAudioEndpointVolume` (Core Audio, documenté), sur la sortie par défaut, comme
  `AudioMeter`. Liste des sorties : `IMMDeviceEnumerator.EnumAudioEndpoints`, nom lu dans le
  magasin de propriétés (`PKEY_Device_FriendlyName`).
- Taille : `IslandModel` gagne un état « volume affiché » qui ajoute la hauteur de la ligne à
  l'île ouverte ; il retombe à faux quand l'île se ferme. Testé.
- Choix de l'icône casque / haut-parleur d'après le nom de la sortie : fonction pure dans
  `Notchlet.Core`, testée.
- Après un changement de sortie, l'égaliseur relit le niveau sur la nouvelle sortie.
- Suivi des touches du clavier : relecture du volume à chaque image tant que la ligne est
  visible (déjà rafraîchie à chaque image pour la progression) plutôt qu'un abonnement COM.

## Hors champ

Le bouton de gauche de la version Mac (aléatoire, répétition, favoris), les boutons de page de
l'accueil, les réglages : étapes suivantes.
