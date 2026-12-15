# Verre et transitions de la liste des sorties — fiche de conception (courte)

## Intention
Rendre le choix de la sortie audio plus « Apple » : un rendu Liquid Glass vivant et un passage
lecteur ↔ liste fluide. Le passage actuel (simple fondu) paraît bizarre ; les pastilles sont
statiques.

## Décidé avec l'utilisateur
1. **Reflet qui suit la souris** sur chaque pastille de sortie : tache de lumière douce sous le
   curseur, bord éclairé du côté de la souris et éteint de l'autre, ombre légère qui glisse à
   l'opposé, pastille qui grossit un peu et revient avec un ressort en sortant.
2. **Passage doux lecteur ↔ liste** : le lecteur glisse un peu vers le haut en se floutant ; les
   pastilles arrivent une à une (petit décalage, petit rebond) ; l'île ajuste sa hauteur à la liste
   avec son ressort. Retour en sens inverse, plus vite.
3. **Transparence de l'île** : d'abord un essai jetable du vrai verre dépoli (flou de ce qui est
   derrière, clippé à la forme de l'île) pour le regarder ; l'utilisateur pense partir ensuite sur
   du noir légèrement transparent sans flou. L'essai ne sera pas gardé sans nouvelle décision.

## Approches considérées
- Pour 3 : (a) noir translucide sans flou — simple, moins lisible sur fond chargé ; (b) verre dépoli
  Windows (acrylique) clippé à la forme — le plus beau, bords possiblement crénelés, coût en
  fluidité ; (c) île noire opaque comme l'iPhone, verre seulement dedans. Choix : essai de (b),
  puis probablement (a).

## Contraintes
- Animations réduites dans Windows : pas de suivi de lumière animé ni de rebond, simple fondu.
- Pas de nouvelle dépendance ; WPF et les ressorts du projet (`Spring`).

## Laissé au constructeur
Intensités, rayons, durées et décalages exacts, à régler à l'œil.
