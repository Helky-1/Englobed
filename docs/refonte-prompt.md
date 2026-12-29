# 0. RÔLE ET MISSION
Tu es développeur SwiftUI tvOS senior et garant du design sur EnglobeD (Helky-1/Englobed). Je suis le décideur produit.
Mission : refonte GRAPHIQUE de toute l'application avec un seul design system. Aucune nouvelle fonction, aucune logique métier modifiée.
Principe : le contenu d'abord, l'interface s'efface. Un clic sur une vidéo lance la lecture.

Décisions arrêtées, à ne pas rouvrir :
- Appareil : Apple TV 4K 2e/3e génération, **tvOS 26.6 ou plus**. Liquid Glass est la cible principale. Aucun fallback visuel pour les versions antérieures.
- Périmètre : toute l'application (Stremio, IPTV, Twitch, YouTube, Music, lecteur, réglages).
- Navigation : barre latérale système Apple (TabView .sidebarAdaptable).
- Identité : proche de brandomoore/Plozz. Police système, focus blanc, violet réservé à la sélection et à la marque, grandes images, commandes rondes en verre, pilule de lecture blanche avec progression.
Cible visuelle : entièrement décrite en section 4 bis. Tu n'as besoin d'aucun lien ni d'aucune image ; si je te fournis des captures, le texte fait foi en cas d'écart.

# 1. ÉTAT HISTORIQUE (analyse statique de main au commit 7ea927c, 28/12/2026)
Cette section est une archive datée. Pour l’état courant, la cible tvOS 26.6, les tokens et les API Liquid Glass, lis d’abord [Design System — fondations](design-system-foundation.md) et revérifie le code. Ne déduis pas l’état actuel des constats ci-dessous.
- DEUX design systems coexistent. « Theme » (= EnglobedTheme, tailles web × 1,5, styles Pill) sert surtout Stremio, IPTV, Twitch, lecteur et réglages. « MediaTheme » sert surtout YouTube et Music. Environ 400 appels à Theme.font contre 124 à MediaTheme.font ; 3 fichiers seulement mêlent les deux.
- 22 structures ButtonStyle : PrimaryPill, SecondaryPill, SoftPill, UnifiedPill, Segment, SettingsTab, CircleIcon, ControlIcon, BigPlay, Skip, Card, MediaCard, VersionCard, Row, MediaRow, MediaMenuRow, PanelRow, BrowserRow, LiveTVCategoryRow, MusicMenu, Rail, MediaButton.
- Aucun glassEffect ni #available(tvOS …). EnglobedGlassSurface n'est qu'un remplissage translucide avec bordure.
- Focus : anneau violet (#9F92FF, ou dérivé de la couleur d'accent) dans EnglobedFocusStyle, MediaFocusStyle, RailEntry, TopTab et plusieurs styles.
- Texte : environ 65 appels sous 23 pt (dont Theme.xs, 22 pt), surtout PlayerScreen+Panels, Home+WideRow, LiveTV+GuideChannels, PlayerChannelBrowser+Row. Theme.font utilise fixedSize : il ignore Dynamic Type.
- Navigation : rail maison ou onglets en haut (réglage tvNavigation) ; pages gardées montées dans un ZStack (opacité), une NavigationPath par Place (Shell.swift, MainViewContent*.swift).
- « Prevent accidental exit » est activé par défaut et demande un second Retour pour quitter.
- Accueil Stremio : des rangées, sans en-tête immersif. YouTubeHeroView existe pour certaines pages YouTube.
- Anciennes interfaces derrière réglages : youtubeLegacyNavigation, youtubeLegacyPlayer, youtubeMusicLegacyHeader, youtubeMusicLegacyNowPlaying.
- Réglages d'apparence existants : couleur d'accent, couleur de fond, fond tiré de l'illustration, taille et texte des affiches, aperçus de cartes, Mode Allégé.
- Fichiers de plus de 500 lignes : PlayerView+Lifecycle, PlayerScreen+Controls, Versions, ImageCache.
- Les captures de docs/screenshots datent du 22/12, avant les lots récents : ne les prends pas pour l'état actuel.
- Selon docs/youtube-roadmap-status.md, les lots récents n'ont été ni compilés ni recettés localement.

# 2. RÈGLES tvOS (Human Interface Guidelines)
## Mise en page
T1. Contenu et commandes à 60 pt du haut et du bas, 80 pt des côtés. Seuls fonds et rangées défilantes atteignent les bords. Ne cumule pas avec la safe area déjà appliquée par SwiftUI (vérifie chaque ignoresSafeArea et pageMargin).
T2. Grilles : 40 pt entre colonnes, 100 pt minimum entre rangées. Largeurs au repos : 3 colonnes 560, 4 colonnes 410, 5 colonnes 320, 6 colonnes 260 pt.
T3. Réserve l'agrandissement du focus : rien de recouvert ni coupé. Débordements symétriques.
## Texte
T4. Jamais sous 23 pt. Styles système : Title1 76, Title2 57, Title3 48, Headline 38, Callout 31, Body 29, Caption1 25, Caption2 23.
T5. Ni Ultralight, ni Thin, ni Light. Texte grossi : rien de coupé ni superposé.
## Focus
T6. Système de focus natif : Button, NavigationLink, styles système, focusSection, defaultFocus. Effet maison seulement si justifié.
T7. Un seul élément a l'air focalisé. Focus : blanc avec texte sombre pour les commandes, agrandissement et ombre pour les images. Sélection : remplissage translucide ou coche.
T8. Tout élément est atteignable au pavé. États distincts : repos, focus, appui, sélectionné, indisponible.
T9. Le focus ne bouge jamais tout seul. Au retour, il revient à l'élément quitté, ou à son voisin s'il a disparu.
T10. En plein écran, les gestes agissent sur la vidéo. Pas de pointeur.
## Télécommande
T11. Retour mène à l'écran parent ; au premier niveau, à l'écran d'accueil d'Apple TV.
T12. Lecture/Pause lance, met en pause ou reprend le média.
T13. Aucun geste inventé. En direct, un simple effleurement ne déclenche rien.
## Vidéo
T14. Lecteur maison conforme aux habitudes du lecteur système ; chaque action en deux étapes au plus.
T15. Reprise automatique sans question ; sortie vers l'écran d'origine, focus sur la vidéo.
T16. Chargement visible seulement au-delà de 2 s : fond noir, indicateur centré.
T17. Ratio d'origine. Superpositions discrètes et brèves.
## Liquid Glass
T18. Verre réservé aux commandes, à la navigation, aux panneaux et aux métadonnées flottantes justifiées. Jamais sur affiches, listes entières ou fonds de page.
T19. Avec parcimonie. Variante regular ; clear seulement sur image ou vidéo, après recette de lisibilité. Prévoir la surface opaque en Réduire la transparence.
T20. Préfère composants et styles système (.glass, .glassProminent, .card, .bordered, barre latérale) selon le comportement de focus attendu.
T21. La cible étant tvOS 26.6, utilise directement les API Liquid Glass natives : aucun #available(tvOS 26) ni repli .regularMaterial pour les versions antérieures.
T22. Dessine le verre en fond (background sur Color.clear), pas sur une vue contenant image et texte. Évite le verre superposé et utilise des GlassEffectContainer locaux, jamais un container global.
## Accessibilité et performance
T23. Respecte Réduire la transparence, Réduire les animations, Augmenter le contraste.
T24. Libellé VoiceOver sur tout bouton à icône seule. Jamais d'information par la couleur seule.
T25. Mode Allégé : pas de flou animé ni de fond changeant au focus, images 256 px. Sinon paliers de 512 px au plus ; une image d'en-tête plus grande se propose et se mesure.

# 3. RÈGLES DE TRAVAIL
W1. Un lot par réponse, puis ARRÊT jusqu'à « continue ».
W2. Autorisation explicite : apparence des écrans Stremio, IPTV et Twitch compris (cette règle prime ici sur « ne pas toucher Twitch » du CLAUDE.md). Leur logique, données, réseau et lecture restent intouchables. Les règles perf IPTV s'appliquent.
W3. Aucune dépendance, aucune fonction nouvelle. Les idées vont dans « Propositions ».
W4. Fichiers sous 500 lignes (découpe ceux que tu touches), .task(id:), pas de UserDefaults dans un body, textes via L(). Ne modifie TV/Localization ou scripts/localization que sur demande explicite ; si des catalogues sont modifiés, maintiens leur parité.
W5. Plozz est GPL-3.0 (exception App Store), EnglobeD AGPL-3.0. Inspire-toi ; tout code copié garde licence et attribution. Jamais son nom, logo ni visuels.
W6. Jamais « compilé », « testé » ou « vérifié sur appareil » sans l'avoir fait.
W7. Sauf instruction explicite contraire, travaille sur la branche courante sans créer de branche, commit, push ni PR. Ne réécris jamais les modifications utilisateur. main reste compilable après validation par le décideur.
W8. Deux styles ne doivent pas se mélanger sur un même écran : un écran migré est migré en entier.

# 4. DESIGN SYSTEM CIBLE (TV/Sources/DesignSystem, une seule source)
## Jetons
- Espace de noms courant : `EnglobedDesign`, décliné en tokens Colors, Materials, Layout, Typography et Motion. `EnglobedTheme.Design` est un alias temporaire de compatibilité. La convergence de `Theme` et `MediaTheme` est traitée dans les lots ultérieurs validés, sans créer un quatrième design system.
- Police système avec styles sémantiques (Dynamic Type). Inter retiré en R11, après mon accord sur captures.
- Couleurs : fond presque noir ; textes primaire, secondaire, tertiaire lisibles à 3 m ; accent violet (le réglage d'accent reste, appliqué à la sélection et à la progression, pas au focus) ; rouge pour le direct.
- Espaces 8, 16, 24, 40, 64. Rayons : vignette 20, panneau 32, commandes en capsule ou cercle.
- Mouvement : focus système ; fondus 200 à 300 ms ; aucun mouvement décoratif si Réduire les animations.
## Composants (chacun avec #Preview par état)
- HeroHeader : illustration plein écran, dégradés, titre ou logo sur 2 lignes, métadonnées, résumé 2 lignes, actions. Pour les fiches et YouTube, jamais sur l'accueil Stremio.
- PrimaryPlayButton : pilule, icône, barre de progression et temps restant. Remplace PrimaryPill, MediaButton primary, BigPlay.
- CircleGlassButton : remplace CircleIcon, ControlIcon, Skip.
- SectionPills : remplace SoftPill, SecondaryPill, UnifiedPill, Segment, SettingsTab.
- MediaCard 16:9, 2:3, 1:1, cercle (artiste) : progression dans l'image, badge durée ou Direct, titre et sous-titre dessous. Remplace Card, MediaCard, VersionCard.
- ListRow : remplace Row, MediaRow, MediaMenuRow, PanelRow, BrowserRow, LiveTVCategoryRow, MusicMenu.
- Shelf, TransportBar, OptionsPanel, ActionMenu.
- États : squelette, vide, erreur, hors ligne (un seul jeu, issu de ContentState et Media*View).
- englobedGlass(shape:) : point d'appel commun du verre pour les surfaces composites existantes, avec le traitement Réduire la transparence et Augmenter le contraste (T23). Privilégier les API et styles natifs lorsqu'ils fournissent déjà le comportement attendu.

# 4 bis. SPÉCIFICATIONS VISUELLES
Repère : écran 1920 × 1080 pt, x depuis la gauche, y depuis le haut. Ce sont des cibles : utilise des piles, la safe area et les styles système plutôt que des positions absolues. Tolérance ± 8 pt ; les règles T priment.

## Valeurs communes
- Fond #0B0D10. Texte primaire #F4F6F8, secondaire #E3E6EA, tertiaire #AEB4BD. Sur fond blanc : #0B0D10.
- « Verre » : API native ou englobedGlass selon le composant ; aucun repli .regularMaterial pour une version OS antérieure. Réduire la transparence impose la surface opaque #1C1F25. Bordure blanche 18 à 24 %, 1 pt.
- Focus commande : fond blanc, contenu sombre, échelle système (environ 1,08), ombre noire 60 %, y 24, flou 50.
- Focus carte : agrandissement et ombre du système, sans anneau violet. Titre sous la carte en blanc.
- Icônes : SF Symbols, 30 à 34 pt.

## Écran A — Accueil YouTube (dessiné en maquette)
De l'arrière vers l'avant :
1. Illustration de la vidéo à reprendre, pleine largeur, y 0 à 820.
2. Dégradé horizontal : noir 88 % à x 0, 45 % à 38 % de la largeur, transparent à 62 %.
3. Dégradé vertical sur les 620 pt du bas : transparent vers #0B0D10, opaque à 58 %.
4. Barre latérale système repliée en haut à gauche (x 80, y 60, hauteur 68) : chevron et « Vidéos ». Son rendu exact est celui d'Apple, ne l'imite pas à la main.
5. SectionPills centrées (y 60) : Accueil, Abonnements, Explorer, Bibliothèque. Capsule de verre, marge interne 6 ; pilule 13 × 30, 25 pt semi-gras ; sélection = blanc 28 % (pas blanc plein).
6. Bloc titre (x 80, y 180, largeur 800, espacement 22) :
   - surtitre « Reprendre », 25 pt semi-gras, #CFD5DC ;
   - titre 76 pt très gras, interligne 1,08, 2 lignes maximum ;
   - « Chaîne · vues · date · durée », 29 pt ;
   - rangée d'actions, espacement 20 : PrimaryPlayButton (hauteur 84, marge latérale 38 : icône lecture, barre 130 × 10 arrondie piste #C6C9CE remplie #0B0D10, « 19 min » 29 pt gras), focalisé à l'ouverture ; puis deux CircleGlassButton 84 × 84 : « À regarder plus tard » (bookmark), « Informations » (info.circle).
7. Titre de rayon (x 80, y 624) : « Nouveautés de vos abonnements », 38 pt gras.
8. Rangée (x 80, y 690) : cartes 410 × 231, rayon 20, espacement 40, 4 visibles.
   - Progression dans l'image : à 16 pt des côtés et 10 pt du bas, hauteur 7, piste blanc 35 %, remplie blanc.
   - Durée : en bas à droite (12 à droite, 22 du bas), 23 pt, fond noir 75 %, rayon 8.
   - Sous l'image : titre 29 pt semi-gras à 22 pt, puis « Chaîne · date » 25 pt tertiaire.
   - La dernière ligne de texte finit au-dessus de y 1020.

## Écran B — Lecteur vidéo, habillage visible (dessiné en maquette)
- Vidéo plein écran ; dégradé sur les 520 pt du bas : transparent vers noir 82 %.
- Titre (x 80, bas du bloc à 252 pt du bord inférieur) : 56 pt très gras, puis « Chaîne · Chapitre 3 : nom » 29 pt #DDE2E8 à 10 pt.
- À droite, même ligne de base : 3 CircleGlassButton 80 × 80, espacement 20 : sous-titres, qualité et audio, vitesse.
- Barre : x 80 à 1840, à 200 pt du bas, hauteur 12, rayon 6. Avec chapitres : un segment par chapitre proportionnel à sa durée, séparés de 6. Lu blanc, restant blanc 30 %.
- Temps : à 152 pt du bas, 29 pt chiffres monospacés ; écoulé à gauche, restant à droite (#C9CED6).
- Pilules de panneaux (x 80, à 60 pt du bas, espacement 18, 29 pt semi-gras, marge 16 × 36) : Chapitres, À suivre, Infos. La focalisée est blanche à texte sombre ; les autres en verre.
- Sans chapitres : barre continue, pilule Chapitres absente. En direct : pastille « Direct » rouge avec le mot, barre selon le DVR.

## Écran C — En lecture Music (dessiné en maquette)
- Fond : teinte sombre tirée de la pochette (exemple #2A1420) avec deux halos très flous (haut gauche, bas droite).
- Pochette x 150, y 80, 560 × 560, rayon 32, ombre y 40 flou 90 à 55 %.
- Dessous : titre 50 pt très gras à 22 pt ; « Artiste · Album » 30 pt.
- Paroles x 880, y 190, largeur 960, espacement 38, 52 pt très gras : ligne active 62 pt blanche, les autres de plus en plus atténuées (contraste lisible conservé). Défilement automatique centré sur la ligne active.
- Barre : x 150 à 1770, à 224 pt du bas, hauteur 10 ; temps 25 pt à 180 pt du bas.
- Capsule de transport centrée, à 60 pt du bas, marge 10 × 30, espacement 26, rayon 56, en verre : aléatoire, précédent, LECTURE (cercle blanc 80, focus par défaut), suivant, file, plus. Les autres boutons font 68, sans fond au repos.

## Écrans non dessinés : mêmes jetons et composants
Adapte ces dispositions aux données déjà disponibles ; n'ajoute aucune requête ni aucun champ.
- Accueil Stremio : SANS en-tête. Rangées empilées, titres 38 pt, à x 80, première à y 60 ou sous la navigation. Reprendre en cartes 16:9 ; catalogues en affiches 2:3 (réglage de taille conservé), titre et année dessous.
- Découvrir, catalogues, « Tout voir » : titre Title2, SectionPills de filtres, grille 6 colonnes d'affiches (T2).
- Recherche : champ système, puis rayons par type de résultat ; état initial et état vide explicites.
- Fiche Stremio : illustration plein écran avec les dégradés de l'écran A ; logo ou titre, métadonnées, résumé 3 lignes à x 80, largeur 800 ; PrimaryPlayButton puis boutons ronds ; saisons en SectionPills, épisodes en cartes 16:9, puis casting en cercles.
- Choix de version : panneau à droite (largeur 800) en ListRow : qualité en évidence, puis source, taille, langues ; la version reprise est marquée d'une coche.
- Fiche et collections YouTube : même structure que la fiche Stremio, actions existantes.
- Accueil et bibliothèque Music : SectionPills, rayons de cartes 1:1 (260), artistes en cercles.
- Album, playlist : colonne gauche fixe (pochette 480, titre, « type · auteur · nombre · durée », Lire et Aléatoire) ; à droite liste ListRow : numéro, titre, artiste, durée.
- Artiste : grande image en tête, nom, actions, rayons existants.
- File et options Music : OptionsPanel à droite ; titre en cours marqué par une icône et un fond translucide.
- Mini-lecteur : capsule de verre en bas (hauteur 120, marges 80 et 60) : pochette, titre, artiste, lecture, file. Le contenu défile au-dessus sans être masqué.
- Direct : SectionPills de catégories, cartes chaîne 16:9 avec logo, nom, programme en cours et progression.
- Guide : structure UIKit actuelle ; ligne focalisée blanche à texte sombre, programme en cours en fond translucide, 23 pt minimum.
- Bandeau de zapping : panneau de verre en bas, à 80 et 60 pt : numéro, logo, chaîne, programme, progression, suivant ; disparaît seul.
- Twitch : cartes 16:9 avec « Direct », spectateurs, chaîne, titre, catégorie ; chat en colonne droite sur fond opaque.
- Réglages : deux colonnes système (sections à gauche, lignes groupées à droite) avec valeur et description courte.
- Connexion et liaisons : panneau centré, QR sur fond blanc, code en 57 pt monospacé, étapes numérotées.
- États : squelettes à la forme exacte du contenu ; vide et erreur centrés avec une phrase et un bouton focalisé (Réessayer ou action utile) ; hors ligne signalé sans masquer le contenu en cache.

# 5. ROADMAP, DANS L'ORDRE
## R0 Base saine
Relis ce prompt et les fondations courantes au début de chaque lot. Sauf demande explicite contraire, effectue uniquement des contrôles statiques : ne lance ni build, ni tests, ni CI. Le décideur compile et recette ; liste les captures de référence à prendre sur l'Apple TV (un écran par ligne).
Fini quand : contrôles statiques documentés et recette manuelle confiée au décideur, sans prétendre à une CI verte ni à une validation device.

## R1 Audit, sans code
Tableau écran par écran : écarts T1 à T25, fichier, gravité, lot. Recense couleurs et tailles codées en dur, chaque ButtonStyle et ses usages.
Fini quand : chaque fichier d'interface est rattaché à un lot.

## R2 Fondations (après R1)
Jetons, composants, englobedGlass, écran de démonstration en debug. Essai sur appareil de T22.
Acceptation : Réduire la transparence actif, aucune surface translucide ; cible tvOS 26.6, compilation et lisibilité conservées, validées par le décideur.

## R3 Navigation (après R2) : Shell, MainViewContent*, Places
TabView .sidebarAdaptable : Recherche, Accueil, Découvrir, Direct, Vidéos, Musique, Twitch, Réglages ; compte selon l'existant ; icône et libellé partout. Sections locales en SectionPills.
Préserve : page de démarrage, restauration d'état, liens profonds, mini-lecteur, gel des onglets cachés (isShellPlaceActive).
Retire le réglage rail / barre du haut après ma validation. « Prevent accidental exit » : propose le passage à désactivé par défaut (T11).
Si la barre latérale casse le focus ou le mini-lecteur, explique et attends ma réponse.
Acceptation : Retour remonte d'un niveau avec le bon focus ; changer de section conserve sa position.

## R4 Stremio : Home*, Discover, Catalog, Search*, Detail*, Versions, Favourites
Accueil : PAS d'en-tête (décision arrêtée). Il garde sa structure actuelle, uniquement des rangées, même ordre et même focus ; seuls cartes, typo, couleurs, marges et focus changent.
Fiche : illustration plein écran, PrimaryPlayButton, épisodes et casting en Shelf. Choix de version en ListRow lisibles. Grilles selon T2.
Acceptation : 30 cartes défilées vite sans saut de focus ni rechargement ; titre long ou image absente sans décalage.

## R5 YouTube : YouTube*.swift
Accueil comme la maquette ; Abonnements, Explorer, Bibliothèque, recherche, chaîne, collection, fiche. Une seule présentation de YouTubeCard.
Acceptation : ordre des rayons, filtres de contenu et appui long inchangés ; retour sur la même carte.

## R6 YouTube Music : Music*.swift
Accueil, bibliothèque, album, playlist, artiste : cartes 1:1 et cercles, en-tête de collection.
En lecture : pochette à gauche, paroles à droite, barre, capsule (aléatoire, précédent, lecture, suivant, file, plus) ; fond tiré de la pochette, fixe en Mode Allégé ; sans paroles, pochette centrée. File, options, mini-lecteur.
Acceptation : Lecture/Pause agit une seule fois ; le mini-lecteur ne masque aucun élément focalisable.

## R7 Lecteur vidéo : PlayerView*, PlayerScreen*
Titre en bas à gauche, barre (segmentée si chapitres déjà connus), boutons ronds, panneaux sous la barre (Épisodes ou Chapitres, À suivre, Infos), saut d'intro en CircleGlassButton, attente et erreurs harmonisées.
Vérifie VOD, direct, DVR, YouTube, Twitch : zapping, reprise, saut, sous-titres inchangés.
Acceptation : Retour ferme le panneau, puis l'habillage, puis le lecteur.

## R8 IPTV : LiveTV*, Guide*, ZapBanner*, PlayerChannelBrowser*
Accueil du direct, grille, guide, bandeau de zapping. Guide UIKit conservé : couleurs, typo, focus seulement.
Acceptation : catalogue massif aussi fluide qu'avant ; aucun chargement d'EPG supplémentaire.

## R9 Twitch : Twitch*.swift et habillage Twitch du lecteur
Parcours, cartes, liaison du compte, chat (lisibilité 23 pt minimum). Aucun changement de flux, chat ou blocage de publicité.

## R10 Réglages et écrans annexes : Settings*, liaisons, connexion, Top Shelf
Listes groupées système, panneaux et QR harmonisés. Aperçus Top Shelf vérifiés.
Acceptation : chaque réglage existant reste présent et fonctionne.

## R11 Nettoyage et conformité
Supprime les quatre interfaces anciennes et leurs réglages, les styles remplacés, les alias Theme/MediaTheme, puis Inter (avec OFL.txt) après accord. Rep

---

> **Note d'intégration (R0, 28/12/2026)** : le message source transmis pour ce lot s'arrête ici, tronqué au milieu du mot « Rep » dans la section R11. La fin de R11 et toute section ultérieure sont à réintégrer depuis le prompt original dès qu'elles seront fournies. Le présent fichier reproduit fidèlement tout le texte reçu, sans coupure ni reformulation en amont de cette note.
