# LOT 4.5 — Lecteur vidéo : audit statique de l'existant

> **Date :** 31 décembre 2026<br>
> **Base :** `main` @ `f81a61e759c033d31c8a6e3eae9015fc4c889536` (LOT 2.4 intégré)<br>
> **Statut :** `IMPLEMENTED` (documentaire — audit et propositions) + `STATICALLY_REVIEWED` + `NOT_RUN` (compilation, tests, recette Apple TV).<br>
> **Code Swift modifié :** aucun. Toute correction issue des constats ci-dessous nécessite un arbitrage utilisateur (roadmap §3.1, étape 5) puis une recette visuelle Phase 6.

## 1. Objectif et périmètre (fiche de lancement)

**Objectif (roadmap §PHASE 4, LOT 4.5) :** analyser l'existant du lecteur vidéo tvOS — overlay, timeline et seek, contrôles, menus audio et sous-titres, focus et disparition des contrôles —, distinguer commandes fréquentes et réglages avancés, et évaluer la proposition d'une vue d'informations techniques facultative n'affichant que les informations réellement disponibles.

**Périmètre :** lecture statique de `TV/Sources/PlayerScreen*.swift`, `PlayerView*.swift`, `PlayerProgressViews.swift`, `PlayerControlButtons.swift`, `LivePlaybackBar.swift`, `YouTubeDVRTrack.swift`, `PlayerExtras.swift`, `DesignSystem/CircleGlassButton.swift`, `DesignSystem/OptionsPanel.swift` et `TV/Sources/Preferences.swift` (réglages lecteur).

**Hors périmètre :** toute modification de code Swift, tout changement de comportement ou de rendu, le moteur AetherEngine lui-même (RS-03), l'univers Twitch (`TwitchChatOverlay`, `TwitchAdBlockOverlay` — restriction du dépôt), les recettes device (Phase 6).

**Dépendances :** Phase 3 stabilisée statiquement (tokens et focus centralisés, LOT 3.3/3.4) ; aucune dépendance bloquante. Les validations d'exécution restent reportées à la Phase 6 (stratégie v1.1) et ne bloquent pas cet audit.

## 2. Architecture de l'existant (constats vérifiés)

### 2.1 Découpage

Le lecteur applicatif est déjà découpé en extensions par responsabilité (convention `Type+*.swift` du dépôt) : 7 248 lignes réparties sur 37 fichiers (`PlayerScreen*` ×17, `PlayerView*` ×15, `PlayerProgressViews`, `PlayerControlButtons`, `LivePlaybackBar`, `YouTubeDVRTrack`, `PlayerExtras`). Aucun fichier ne dépasse ~500 lignes (plus gros : `PlayerScreen+Panels.swift`, 490). `PlayerScreen` (206 l.) porte la création du `PlayerModel` ; `PlayerChrome` (`PlayerScreen+Chrome.swift`, 451 l.) porte l'overlay ; `PlayerModel` (`PlayerView*.swift`) porte la logique moteur.

### 2.2 Overlay (chrome)

`PlayerChrome.body` empile des couches dédiées (`chromeStack`, `PlayerScreen+Chrome.swift:125-134`) : surface vidéo, couche Twitch, gestes, canal (bandeau de zap `EngineZapBannerSlot`, browser chaînes), statut (badge de skip, offre SponsorBlock, vitesse maintenue, `StatsOverlay`, `PlayerWaitingOverlay`, carte d'échec), contrôles (`topBar`/`bottomBar` ou HUD canal), panneaux latéraux (`PlayerPanelView`, transition trailing), couche trailing (notices, « Are you still watching? », up-next, boutons de skip). Dégradés de lisibilité : haut `.black.opacity(0.55)` (`PlayerScreen+Controls.swift:28`), bas `.black.opacity(0.82)` sur 520 pt de haut (`:78-82`).

### 2.3 Timeline et seek

- **VOD** : `ProgressTrack` (`PlayerProgressViews.swift:30`) — segments par chapitre, tampon, tête de lecture 14 pt visible au focus/scrub ; `ScrubPreviewOverlay` (`:131`) — vignette de prévisualisation 320×260, horloge cible, vitesse, titre de chapitre ; valeur VoiceOver en pourcentage (`progressAccessibilityValue`, `:96`).
- **Seek** : pas configurable (`prefs.seekStep`, défaut 10 s) ; appui répété gauche/droite = scrub accéléré 10×/30×/60×/120× (`PlayerView+Scrub.swift:54`) ; swipe sur la barre en pause ; badge cumulé `SkipBadgeView` (`PlayerScreen+SkipBadge.swift`) ; maintien de Select = vitesse accélérée (`prefs.holdRate`).
- **Live IPTV** : `LivePlaybackBar` (`LivePlaybackBar.swift`) — badge EN DIRECT, logo, numéro, nom, programme now/next, progression EPG via `RefonteProgressBar`, « Reste … min » (unique propriétaire du temps restant depuis LOT 4.8 F4).
- **Live YouTube DVR** : `YouTubeDVRTrack` (`YouTubeDVRTrack.swift`) — range DVR borné, skip ±step, retour au direct.
- **HUD canal** : `ChannelLiveOverlay` (`PlayerScreen+Overlays.swift:101`) — overlay léger auto-masqué après 3,5 s (`PlayerScreen+Controls.swift:32-40`).

### 2.4 Contrôles

Bloc transport (`PlayerScreen+Controls.swift:226`) : lecture/pause proéminente (focus par défaut, `.prefersDefaultFocus`), chaîne précédente (IPTV), badge LIVE + retour au direct (YouTube DVR), qualité et chat (Twitch), recul/avance ±step (VOD), contrôle Anime4K, pilules de panneaux, bouton Stats. Composants : `CircleGlassButton` (80 pt dans le lecteur, style `RefonteCommandButtonStyle` cercle) et `PlayerCapsuleButton`/`PlayerCircleTextButton` (`PlayerControlButtons.swift`).

### 2.5 Menus audio et sous-titres

`PlayerPanelView` (`PlayerScreen+Panels.swift`) dans `OptionsPanel` (`DesignSystem/OptionsPanel.swift`) :
- **`.tracks`** (sous-titres) : option « Off », piste active, filtre `prefs.listOnlyMyLanguages` avec ligne « More languages », message de fallback YouTube (`:42`) ;
- **`.audio`** : piste automatique YouTube, détail codec/canaux/Atmos/DTS:X/commentaire/audiodescription (`audioDetail`, `:457`), message si piste unique ;
- **`.sync`** : décalages sous-titres (pas 0,1 s) et audio (pas 0,05 s) avec reset, explication affichée (`:119`) ;
- Focus initial calculé par panel (`initialFocusID`, `:201`) ; fermeture par Menu avec retour du focus à l'origine (`closePanel`, `PlayerScreen+Gestures.swift:62-70`) — conforme à `design-regles.md`.

### 2.6 Focus et disparition des contrôles

- `PlayerFocus` (`PlayerChromeTypes.swift:2-6`) : 27 cas dont `surface`, `bar`, `play`, panneaux, skip, up-next ; `PlayerPanel` (`:10`) : 10 cas.
- Masquage automatique : `wake()` (`PlayerScreen+Gestures.swift:29-40`) masque les contrôles après **5 s fixes** si lecture en cours, sans panneau, sans échec, hors scrub et browser fermé ; le focus retourne à `.surface` (zone vidéo focusable portant `accessibilityLabel("Play")` + trait bouton, `PlayerScreen+Chrome.swift:174-179`).
- À l'ouverture : contrôles masqués d'emblée sur les chaînes IPTV (focus `.surface`, HUD canal flashé) ; affichés avec focus `.play` ailleurs (`PlayerScreen+Chrome.swift:340-352`).
- Menu/Retour (`handleExitCommand`, `PlayerScreen+Gestures.swift:173-198`) : ferme le browser, puis le panneau, puis masque les contrôles si affichés, sinon ferme le lecteur.
- Le délai de 5 s n'est **pas configurable** (aucun réglage exposé dans `SettingsView+Playback.swift`).

### 2.7 Commandes fréquentes vs réglages avancés

La distinction est **déjà structurelle** : commandes fréquentes en boutons cercle du bloc transport (lecture/pause, ±seek, chaîne précédente) ; réglages avancés derrière des pilules ouvrant des panneaux (Audio, Episodes, Chapters, Sync, Lyrics, View information) ou des toggles secondaires (Stats, qualité, vitesse, chat). Constat conforme à la fiche, sans correction.

### 2.8 Vue d'informations techniques facultative

**Elle existe déjà sous deux formes complémentaires** :
- `StatsOverlay` (`PlayerExtras.swift:11-63`) : superposition technique activable par le bouton Stats (`.stats`) — fichier, codec/taille/fps vidéo, format source→écran + profil DV, bitrate, décodeur, audio, route, tampon ; rafraîchissement 1 s ;
- `YouTubePlayerInfoPanel` (`PlayerScreen+YouTubeInfo.swift`) : panneau `.youTubeInfo` — titre, description, rail « Up next » YouTube.

La fiche « proposer une vue d'informations techniques facultative » est donc **déjà satisfaite** : proposition = documenter l'existant et ne pas créer de vue supplémentaire.

### 2.9 « N'afficher que les informations réellement disponibles »

Déjà appliqué : `StatsOverlay` n'affiche le filename que s'il est non vide, le bitrate seulement s'il est > 0, et « – » pour les valeurs absentes (`PlayerExtras.swift:34-60`) ; `YouTubePlayerInfoPanel` masque la description vide et ne rend le rail Up next que s'il est alimenté ; les pilules de panneaux sont conditionnées (`panelPills`, `PlayerScreen+Controls.swift:304` : Episodes si épisode, Chapters si chapitres non vides, Lyrics si paroles, Sync si non live, Audio selon capacités YouTube). Constat conforme, sans correction.

## 3. Constats et anomalies

| ID | Constat (preuve fichier:ligne) | Gravité proposée |
|---|---|---|
| **C1** | Valeurs en dur hors tokens dans le chrome lecteur : dégradés `.black.opacity(0.55)` (`PlayerScreen+Controls.swift:28`) et `.black.opacity(0.82)` + hauteur 520 (`:78-82`) ; paddings magiques `shown ? 300` (`PlayerScreen+Chrome.swift:311`) et `shown ? 240` (`PlayerScreen+SkipBadge.swift:33`) liés à la hauteur du chrome ; `padding(.horizontal, 36)` hors de l'échelle 8/16/24/32/40/48/64/80 (`PlayerControlButtons.swift:23`, échelle : `design-regles.md`) ; tête de lecture 14 pt et hauteurs 12/16 (`PlayerProgressViews.swift:47,51,54`) ; aperçu 320×260 (`:136-137`) ; overlay canal 320/520 et opacités 0.16/0.30 (`PlayerScreen+Overlays.swift:136,152-157`) ; logo 64×36 (`LivePlaybackBar.swift:90`) | P3 — cohérence DS ; cibles de rendu à arbitrer avec recette |
| **C2** | Opacités de piste en dur 0.30/0.35 dans `ProgressTrack` (`PlayerProgressViews.swift:69,71,82,84`) et `YouTubeDVRTrack` (`YouTubeDVRTrack.swift:30`), `trackColor: Color.white.opacity(0.30)` dans `LivePlaybackBar.swift:112` et `ChannelLiveOverlay` (`PlayerScreen+Overlays.swift:152`) | P3 — territoire **A5** (priorité de tokenisation des opacités, arbitrage LOT 3.1 toujours ouvert) et lié à RP-21 |
| **C3** | Multiplication des contrats de progression dans le lecteur : `ProgressTrack` (VOD + chapitres + scrub), `YouTubeDVRTrack` (DVR), `RefonteProgressBar` réutilisée par `LivePlaybackBar` et `ChannelLiveOverlay` — en plus du couple `RefonteProgressBar`/`PlaybackProgressBar` déjà tracée RP-21 | P3 — spécialisations métier vraisemblablement justifiées (chapitres, DVR, EPG) ; statu quo documenté proposé, à arbitrer avec RP-21 |
| **C4** | Masquage automatique des contrôles après 5 s **fixes non configurables** (`PlayerScreen+Gestures.swift:33`) ; au masquage, focus sur `.surface` portant label « Play » et trait bouton (`PlayerScreen+Chrome.swift:174-179`) — comportement VoiceOver non observable sans device | P2 — point de recette Phase 6 (VD-08) ; éventuel réglage de délai à arbitrer, aucune anomalie affirmée statiquement |
| **C5** | `UnattendedPlays.count` (`PlayerScreen+Overlays.swift:9-10`) : variable statique mutable globale (`@MainActor`) partagée entre instances de `PlayerScreen` pour le « Are you still watching? » | P3 — état global ; pas de défaut démontré statiquement, à revérifier à la compilation Phase 6 (RS-02) |

**Non-constats (vérifiés conformes, sans correction) :** distinction fréquentes/avancés (§2.7) ; vue d'informations techniques existante (§2.8) ; informations absentes non affichées (§2.9) ; fichiers sous le seuil ~500 lignes (§2.1) ; retour de focus des panneaux conforme à `design-regles.md` (§2.5).

## 4. Propositions soumises à arbitrage (aucune exécutée)

- **A1 (C1/C2)** : tokeniser les valeurs du chrome lecteur dans `EnglobedDesign`/`EnglobedMetrics` (dégradés, hauteurs, paddings 300/240, opacités de piste) **à valeurs strictement identiques**, sur le modèle du LOT 3.3 — à planifier avec l'arbitrage A5 (opacités) et une recette visuelle Phase 6. Tant que les cibles ne sont pas arbitrées : **signalé sans correction**, comme RP-15 au LOT 3.2.
- **A2 (C3)** : documenter en statu quo les contrats de progression spécialisés du lecteur (chapitres/DVR/EPG) et les rattacher explicitement à RP-21 pour l'arbitrage de fusion éventuelle.
- **A3 (C4)** : arbitrer l'opportunité d'un réglage « délai de masquage des contrôles » ; dans tous les cas, recetter le comportement VoiceOver du masquage/repli de focus en Phase 6 (VD-08).
- **A4 (C5)** : aucune action proposée sans défaut démontré ; revérification à la compilation Phase 6.

## 5. Vérifications

**Exécutées dans le sandbox (31/12/2026) :** lecture intégrale des fichiers listés §1 ; relevés lexicaux avec preuves fichier:ligne (grep repo-wide des valeurs en dur, des délais, des contrats de progression) ; recomptage des cas `PlayerFocus` (27) et `PlayerPanel` (10) ; mesure des tailles de fichiers (max 490 lignes) ; vérification des réglages lecteur exposés dans `SettingsView+Playback.swift` et `Preferences.swift`.

**Non exécutés (`NOT_RUN`) :** compilation tvOS, type-check, six suites SPM, recette Apple TV (focus Siri Remote, VoiceOver, lisibilité à distance, Reduce Motion/Transparency). `swift`, `xcodegen` et `xcodebuild` sont absents du sandbox. Rien dans ce lot n'est déclaré `PASSED`.

## 6. Risques restants et suite

- **RS-02/RS-06/VD-07/VD-08 inchangés** : le lecteur n'a pas été compilé ni recetté sur le HEAD courant ; l'audit est lexical.
- **RS-03** : l'audit n'a vérifié aucun symbole `engine.*` ; la compatibilité AetherEngine reste vérifiée lexicalement seulement (VD-04 `BLOCKED`).
- C1–C5 alimentent le registre des risques ; les corrections éventuelles seront des sous-lots séparés après arbitrage (A1–A4) et recette Phase 6.
- Suite recommandée : arbitrage utilisateur A1–A4, puis recette lecteur complète en Phase 6 (checklist VD-05) incluant overlay, seek, panneaux audio/sous-titres et masquage des contrôles.
