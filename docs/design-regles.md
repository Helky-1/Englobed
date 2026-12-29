# Règles graphiques tvOS

Ces règles s’appliquent à toute modification d’interface dans `TV/Sources`. Les valeurs et l’architecture détaillée sont dans [Design System — fondations](design-system-foundation.md) et la [cartographie des composants](design-system-components.md).

- La cible minimale est **tvOS 26.6** ; aucun fallback visuel pour tvOS 18 à 26.5.
- Les tokens courants passent directement par `EnglobedDesign`. L’alias `EnglobedTheme.Design` a été supprimé en phase 1F ; ne pas le réintroduire.
- Utiliser `SectionHeader` pour les titres de sections communs et `SourceBadge` pour les badges neutre, Direct et accent ; ne pas recréer des variantes locales sans besoin spécialisé démontré.
- Réutiliser `EnglobedMessageStateView` pour les états pleins, `MediaErrorView` pour les erreurs inline et les skeletons existants pour le chargement. Leurs fills passent par `skeletonSurface` ; ne pas ajouter de shimmer global ou animé dans les rails.
- Les marges 80 × 60 sont fournies par la safe area ; ne jamais les doubler.
- Utiliser les espacements 8, 16, 24, 40 et 64.
- Les cartes ont une largeur fixe : 410, 320 ou 260 ; la hauteur suit le ratio de l’image.
- Les cartes sont **nues** : `.buttonStyle(.borderless)` et `.hoverEffect(.highlight)` sur l’artwork seul (après `clipShape`, badges et progression compris). Pas de plateau gris (`.card`), pas de second effet de focus (ni scale, ni ombre, ni contour maison). Le texte reste sur le fond de page, aligné sur les bords de l’artwork.
- Affiches 2:3 (rangées et grilles) : titre et année visibles **au focus seulement**, hauteur réservée (opacité, pas de saut de layout), en respectant le réglage `posterLines`. Cartes d’épisode : titre sur 1 ligne et durée toujours visibles, résumé (3 lignes max) au focus seulement dans un espace réservé. Autres cartes 16:9 (direct, YouTube, musique) : titre toujours visible.
- Les libellés des boutons, pilules et badges tiennent sur une ligne.
- Privilégier les composants, styles de boutons et le focus natifs tvOS. Ne pas créer un second système de focus.
- Réserver Liquid Glass aux commandes, à la navigation, aux panneaux et aux métadonnées flottantes justifiées. Ne pas verrer les affiches, les rails entiers ou les fonds de page.
- Commandes (styles `RefonteCommandButtonStyle`) : appliquer le verre **directement sur le label** via `englobedGlass`, une seule surface, contenu net au-dessus. Ne pas poser `Color.clear.englobedGlass` en background d’un label, surtout dans un `GlassEffectContainer` (le contenu est absorbé dans la couche de verre et flouté). Pour une surface composite existante (panneau), appliquer `englobedGlass` après le layout sur `Color.clear`. Ne pas superposer deux surfaces verre.
- Sélection (saison, favori, vu) : **blanc translucide**, plus de violet. Le violet (accent) est réservé à la progression et aux badges « vu ».
- `PrimaryPlayButton` : verre au repos, blanc uniquement au focus ; libellé explicite (« Lecture » / « Reprendre » + temps restant s’il y a une progression, code d’épisode conservé), jamais la durée seule.
- Utiliser `GlassEffectContainer` uniquement pour un groupe local d’effets qui partagent leur rendu. Ne pas créer de container global.
- `.clear` est réservé à une image ou à une vidéo ; `.interactive()` à un élément custom réellement interactif.
- Réduire la transparence impose la surface opaque `#1C1F25`. Réduire les animations et le Mode Allégé suppriment les animations non essentielles.
- Le texte reste lisible au repos, au focus, lorsqu’il est sélectionné et lorsqu’il est désactivé.
- Tout panneau ouvert reçoit le focus et se ferme avec Menu, en rendant le focus à son origine.
- Aucune coupure nette d’image et aucun contenu hors de son panneau.
- Tout texte passe par `L()` avec ses traductions dans les catalogues.
- Avant de modifier un composant partagé, lister les écrans qui l’utilisent et vérifier chacun.
