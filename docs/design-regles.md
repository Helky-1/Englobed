# Règles graphiques tvOS

Ces règles s’appliquent à toute modification d’interface dans `TV/Sources`. Les valeurs et l’architecture détaillée sont dans [Design System — fondations](design-system-foundation.md) et la [cartographie des composants](design-system-components.md).

- La cible minimale est **tvOS 26.6** ; aucun fallback visuel pour tvOS 18 à 26.5.
- Les tokens courants passent directement par `EnglobedDesign`. L’alias `EnglobedTheme.Design` a été supprimé en phase 1F ; ne pas le réintroduire.
- Utiliser `SectionHeader` pour les titres de sections communs et `SourceBadge` pour les badges neutre, Direct et accent ; ne pas recréer des variantes locales sans besoin spécialisé démontré.
- Réutiliser `EnglobedMessageStateView` pour les états pleins, `MediaErrorView` pour les erreurs inline et les skeletons existants pour le chargement. Leurs fills passent par `skeletonSurface` ; ne pas ajouter de shimmer global ou animé dans les rails.
- Les marges 80 × 60 sont fournies par la safe area ; ne jamais les doubler.
- Utiliser les espacements 8, 16, 24, 40 et 64.
- Les cartes ont une largeur fixe : 410, 320 ou 260 ; la hauteur suit le ratio de l’image.
- Les libellés des boutons, pilules et badges tiennent sur une ligne.
- Privilégier les composants, styles de boutons et le focus natifs tvOS. Ne pas créer un second système de focus.
- Réserver Liquid Glass aux commandes, à la navigation, aux panneaux et aux métadonnées flottantes justifiées. Ne pas verrer les affiches, les rails entiers ou les fonds de page.
- Pour une surface composite existante, appliquer `englobedGlass` après le layout sur `Color.clear`. Ne pas superposer deux surfaces verre.
- Utiliser `GlassEffectContainer` uniquement pour un groupe local d’effets qui partagent leur rendu. Ne pas créer de container global.
- `.clear` est réservé à une image ou à une vidéo ; `.interactive()` à un élément custom réellement interactif.
- Réduire la transparence impose la surface opaque `#1C1F25`. Réduire les animations et le Mode Allégé suppriment les animations non essentielles.
- Le texte reste lisible au repos, au focus, lorsqu’il est sélectionné et lorsqu’il est désactivé.
- Tout panneau ouvert reçoit le focus et se ferme avec Menu, en rendant le focus à son origine.
- Aucune coupure nette d’image et aucun contenu hors de son panneau.
- Tout texte passe par `L()` avec ses traductions dans les catalogues.
- Avant de modifier un composant partagé, lister les écrans qui l’utilisent et vérifier chacun.
