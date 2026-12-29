# Règles graphiques tvOS

Ces règles s’appliquent à toute modification d’interface dans `TV/Sources`. Les valeurs et l’architecture détaillée sont dans [Design System — fondations](design-system-foundation.md) et la [cartographie des composants](design-system-components.md).

- La cible minimale est **tvOS 26.6** ; aucun fallback visuel pour tvOS 18 à 26.5.
- Les tokens courants passent directement par `EnglobedDesign`. L’alias `EnglobedTheme.Design` a été supprimé en phase 1F ; ne pas le réintroduire.
- Utiliser `SectionHeader` pour les titres de sections communs, `SourceBadge` pour les badges neutre, Direct et accent, et `QualityBadge` pour les métadonnées techniques des sources ; ne pas recréer des variantes locales sans besoin spécialisé démontré.
- Réutiliser `EnglobedMessageStateView` pour les états pleins, `MediaErrorView` pour les erreurs inline et les skeletons existants pour le chargement. Leurs fills passent par `skeletonSurface` ; ne pas ajouter de shimmer global ou animé dans les rails.
- Les marges 80 × 60 sont fournies par la safe area ; ne jamais les doubler.
- Utiliser les espacements 8, 16, 24, 32, 40, 48, 64 et 80. `space32` sert au rythme rapproché et au titre→rangée des fiches ; `space80` sépare deux sections principales.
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

## Passe « Apple TV épuré » — fiches et Accueil (29 décembre 2026)

- `HeroHeader` conserve ses métriques standard hors fiche. Sur Film, le bloc est calé en bas d’un header de 800 pt ; sur Série, il occupe 640 pt. Les textes font 860 pt maximum, le logo 700 × 200 pt, les infos tiennent sur une ligne avec deux genres maximum et le résumé sur trois lignes (Film) ou deux (Série). Les espacements sont 24/32/24/48 pt, avec 24 pt entre les boutons. L’artwork full-bleed utilise un dégradé long sans ligne de coupure ; Reduce Transparency utilise la surface opaque.
- Sur un film, l’ordre est Distribution, Titres similaires, Informations. Les sections sont séparées de 80 pt, leur titre de sa rangée de 32 pt et les cartes de 48 pt. Les portraits font 200 × 200 pt avec une zone de texte de hauteur fixe et un focus natif circulaire. Les informations sont des textes focusables dans une grille, sans surface grise ; les champs absents et les sections vides ne sont pas rendus.
- Sur une série, « Saison 0 » devient « Spéciaux » et passe en dernier, sans coche de sélection. Les épisodes utilisent des cartes de 384 pt : quatre sont entières et la cinquième dépasse. Le focus sur un épisode place les saisons en haut afin de montrer les cartes entières.
- `VersionsView` remplace le panneau latéral par un `fullScreenCover` opaque assombri à partir de l’artwork. La colonne gauche de 480 pt présente l’affiche, le titre, l’épisode, le compteur, Actualiser puis les filtres verticaux avec compteurs. À droite, la meilleure source lisible est « Recommandée », suivie des groupes 4K, 1080p et Autres. Gauche/droite mémorise la position dans chaque colonne ; Menu ferme l’écran et le `fullScreenCover` rend le focus à son origine.
- Une source présente trois lignes : qualité, audio/canaux/langues/taille, puis addon/groupe/fichier. Le fichier est tronqué au milieu sur une ligne et occupe trois lignes au focus. `StreamTriage` lit `filename`, `title`, `name` et `description` même lorsqu’un filename existe ; `behaviorHints.videoSize` est prioritaire. Aucune métadonnée absente n’est inventée, « MULTi » reste « MULTi », et « En cache » exige une indication explicite positive. Les torrents non lisibles sont grisés, en fin de liste, avec leur raison.
- `QualityBadge` est texte seul, haut de 40 pt et rayon de 8 pt. Le contour blanc translucide et le texte monochrome s’inversent en encre sur une ligne focalisée ; seuls « 4K » et « Dolby Vision » ont un fond blanc plein au repos, inversé en encre au focus. Cinq badges maximum par ligne, ordre qualité puis audio/canaux/langues/taille, aucun retour à la ligne et label VoiceOver explicite.
- Une reprise film affiche « Reprendre · temps restant » et une commande texte « Depuis le début ».
- `HomeHeroHeader` lit `ArtWash.item`, donc le même délai de 350 ms que le fond. Il réserve 400 pt et des hauteurs de texte fixes pour ne pas déplacer les rails au focus, n’a aucun bouton et respecte `artBackground`. Son fondu est supprimé avec Reduce Motion et le Mode Allégé.
- La première rangée d’Accueil est « Reprendre » en 16:9 ; les rangées de catalogues conservent leur format et les réglages de cartes existants.
- Cette passe remplace la règle « distribution visible sans défiler » : sur Film, seuls le titre Distribution et le haut des portraits dépassent sous le header pour inviter à défiler. Sur Série, les saisons et le haut des épisodes restent visibles.
- Statut : implémentation et contrôles statiques uniquement, sans build tvOS ni recette device.
