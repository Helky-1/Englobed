# Règles graphiques tvOS

Ces règles s’appliquent à toute modification d’interface dans `TV/Sources`.

- Les marges 80 × 60 sont fournies par la safe area ; ne jamais les doubler.
- Utiliser les espacements 8, 16, 24, 40 et 64.
- Les cartes ont une largeur fixe : 410, 320 ou 260 ; la hauteur suit le ratio de l’image.
- Les libellés des boutons, pilules et badges tiennent sur une ligne.
- Le verre est toujours un `.background` ajusté au contenu.
- Le texte reste lisible au repos, au focus, lorsqu’il est sélectionné et lorsqu’il est désactivé.
- Tout panneau ouvert reçoit le focus et se ferme avec Menu, en rendant le focus à son origine.
- Aucune coupure nette d’image et aucun contenu hors de son panneau.
- Tout texte passe par `L()` avec ses traductions dans les catalogues.
- Avant de modifier un composant partagé, lister les écrans qui l’utilisent et vérifier chacun.
