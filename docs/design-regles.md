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
- Les valeurs de focus (scales, ombres, anneaux, réserves, durées média) sont **centralisées dans `EnglobedMetrics`** (variantes `media`/`commande`/`rail`/`direct`, LOT 3.3) et le socle Direct dans `LiveTVStyle` (`focusFill`/`focusScaleValue`, LOT 3.4 A9) : ne pas redéclarer de littéraux de focus dans les vues ; réutiliser les jetons existants (`MediaTheme.focus*` délègue à `EnglobedMetrics`).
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
- L’Accueil affiche directement ses rangées, sans en-tête au-dessus de « Reprendre » ; le fond conditionné par `artBackground` reste géré par `WashBackground`.
- La première rangée d’Accueil est « Reprendre » en 16:9 ; les rangées de catalogues conservent leur format et les réglages de cartes existants.
- Cette passe remplace la règle « distribution visible sans défiler » : sur Film, seuls le titre Distribution et le haut des portraits dépassent sous le header pour inviter à défiler. Sur Série, les saisons et le haut des épisodes restent visibles.
- Statut : implémentation et contrôles statiques uniquement, sans build tvOS ni recette device.

## Passe « Direct (IPTV) refondu » — exceptions locales à cet écran

L'écran **Direct** (`LiveTVView` et ses extensions `LiveTV+*`, guide UIKit et pile
SwiftUI compris) déroge à deux règles générales de ce document, sur décision produit.
**Ces exceptions ne s'appliquent qu'à cet écran** :

- **Le violet est la couleur de focus et de sélection** sur le Direct (bordure
  `#7B68F5`, fond de focus dégradé `#7B68F5` de 40 % à 15 % à 100°, catégorie
  sélectionnée `#8B7BFF` à 32 %, pilule active Liste/Guide `#8B7BFF` → `#6A55E8`,
  progression `#9F92FF` sur piste blanche à 20 %). Partout ailleurs, la sélection
  reste blanche translucide et le focus natif s'applique.
- **Les cartes de chaîne utilisent un style de focus personnalisé**
  (`LiveTVCardFocusStyle`, `LiveTVChromeButtonStyle` pour les contrôles) : ni `.card`,
  ni `.borderless` + `hoverEffect`. Au repos, la carte n'a **aucun fond** ; au focus :
  dégradé violet, bordure 3 pt `#7B68F5`, ombre violette (40 %, rayon 30, y 18),
  échelle 1,03 (1,0 avec « Réduire les animations »), 0,98 pressé.

Autres spécificités du Direct (jetons dans `TV/Sources/LiveTVStyle.swift`, seul
fichier où ces couleurs sont écrites) :

- Fond dégradé `#10132A` → `#0A0C16` + halo radial `#2A2358` (centre 85 % / -10 %,
  rayon ≈ 1200 × 700). Avec « Réduire la transparence » : fond uni `#10132A`, focus
  en aplat opaque `#3A3280`, aucun halo.
- **Nom de chaîne affiché en entier, jamais coupé** : aucun `lineLimit`, aucun
  `truncationMode`, aucun `minimumScaleFactor` sur le nom (carte et colonne chaîne du
  guide, `numberOfLines = 0` côté UIKit) ; `.fixedSize(horizontal: false, vertical: true)`
  et la carte / la ligne grandit (hauteur calculée et mise en cache par chaîne dans le
  guide). Les cartes d'une même rangée partagent la hauteur de la plus grande.
- **Nom affiché = nom brut de la playlist, intact** : préfixe (`FR:`), jetons de
  qualité (`HD`, `FHD`, `4K`, `SD`) et ponctuation sont conservés à l’affichage —
  `FR: TF1 HD` s’affiche tel quel, **avec** le badge `HD`. `IPTVChannelDisplayName`
  (IPTVKit, regex statiques, calculé une fois par chaîne) ne fait que **détecter** la
  qualité pour le badge ; aucun jeton = pas de badge, jamais deviné, jamais détecté en
  ouvrant un flux. Le badge réutilise `QualityBadge` avec `invertsOnFocus: false`
  (l’encre sombre au focus serait illisible sur le violet). Le tri, la recherche,
  l’EPG, les identifiants et la lecture utilisent toujours le nom brut ;
  `IPTVChannelNameNormalizer.normalize` n’est pas modifié.
- **Aucun mot coupé au milieu** : fini les points d’arrêt invisibles (zero-width
  space), qui pouvaient scinder un mot ordinaire. Le retour à la ligne se fait **par
  mot** : guide UIKit en `.byWordWrapping` (label de mesure configuré identiquement,
  `sizeThatFits`), wrap par mot côté SwiftUI. Un mot qui ne tient pas en fin de ligne
  passe entier à la suivante ; **seul un mot plus large que toute la ligne** (ex. 50
  caractères sans espace) est scindé, sans débordement ni « … ».
- **Initiales sans logo** (`IPTVChannelInitials`, IPTVKit, fonction pure testée) :
  calculées depuis le nom brut, jamais depuis le préfixe. Texte après le premier `:`,
  sinon retrait d’un préfixe de 2–3 lettres suivi de `|` (`FR|`, `|FR|`), retrait des
  jetons de qualité (initiales seulement), repli sur le nom brut s’il ne reste rien,
  puis première lettre de chaque mot (3 max) ou 3 premières lettres d’un mot unique.
- **Guide — fenêtre 2 / 3 / 6 h (défaut 3)** : `guideHourOptions = [2, 3, 6]` ; une
  ancienne valeur 12/24 persistée retombe sur 3 (`clampedHours`). Assez large pour que
  les programmes de 30 min ne se chevauchent plus.
- **Cellules programme sans chevauchement** : la largeur suit la durée réelle (plus de
  plancher de 64 pt) ; sous le seuil de lisibilité
  (`GuideUIKitTheme.minimumReadableTitleWidth`) la cellule s’affiche sans texte, le
  titre restant dans le label VoiceOver.
- Menu des catégories vertical masquable (colonne 320 pt, poignée 72 pt
  `sidebar.right`), état persisté via `PrefKey.liveCategoryMenuHidden` lu dans la même
  hydratation que les autres préférences Direct ; grille 3 colonnes menu affiché /
  4 colonnes masqué, colonnes `.flexible()` sans largeur calculée sur 1920 en dur.
  **Réouverture** : `ScrollViewReader` — à l’apparition le menu défile jusqu’à la
  catégorie sélectionnée **puis** lui donne le focus (la `LazyVStack` ne l’a pas
  forcément créée) ; au premier affichage de l’écran, le focus reste sur la chaîne.
- Les autres écrans sont inchangés : `QualityBadge` garde `invertsOnFocus: true` par
  défaut (écran Sources identique), `ChannelLogo`, `ChannelArtwork`, `MediaCard`,
  `SectionPills` et les styles de focus natifs ne sont pas modifiés ; le logo voisin du
  bandeau de zapping conserve sa taille via `GuideUIKitTheme.logoSize`.

Statut : implémentation et contrôles statiques, sans build tvOS ni recette device.
Tests IPTVKit (noms affichés, initiales) exécutés et verts sous Swift 6.1 (fichiers
Foundation-only, toolchain Linux) ; suite complète et build IPA via la CI macOS
(`build-ipa`).
