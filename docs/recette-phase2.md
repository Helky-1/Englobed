# Recette Apple TV — Phase 2 (post-audit)

- **Date de préparation** : 29 décembre 2026
- **Base code** : `main` au commit `d7c9675`
- **Contenu** : checklist de validation device pour tous les changements poussés cette session + les phases 1A–1F jamais recettées.
- **Important** : aucun de ces changements n'a été compilé ni testé. Cette recette est la première validation réelle.

---

## 0. Préliminaires — Build et lancement

- [ ] Générer le projet Xcode (`xcodegen generate`) et vérifier la cible **tvOS 26.6** pour l'app et le Top Shelf.
- [ ] Compiler le variant AetherEngine par défaut. Si utilisé : `HEIGHT_CHANNELS=on bash scripts/make-ipa.sh`.
- [ ] Exécuter les **six suites de tests** :
  ```bash
  swift test --package-path Packages/EnglobeDCore
  swift test --package-path Packages/YouTubeKit
  swift test --package-path Packages/YouTubeMusicKit
  swift test --package-path Packages/StremioKit
  swift test --package-path Packages/IPTVKit
  swift test --package-path Packages/TwitchKit
  ```
- [ ] Vérifier la parité de localisation : `python3 scripts/localization/build.py --check-youtube`
- [ ] Installer sur Apple TV et lancer. Vérifier le démarrage sans crash.
- [ ] **Si le build échoue** : les découpes de fichiers de cette session sont les suspects prioritaires (fichiers déplacés mécaniquement). Vérifier en premier : `PlayerView+Load.swift`, `PlayerView+Recovery.swift`, `ImageCache+Support.swift`, `IPTVStore+PlayRequest.swift`, `PlayerScreen+Zap.swift`, `PlayFlow+Types.swift`.

---

## 1. Typographie — Phase 0 (commit `e3d3d45`)

**Changement** : la police Inter `fixedSize` a été remplacée par la police système (Dynamic Type) sur toutes les pages et plusieurs composants.

- [ ] **Toutes les pages sidebar** : le texte rend en **SF Pro** (plus Inter). Comparer avec une capture d'avant si disponible.
- [ ] **Dynamic Type** : Réglages tvOS → Accessibilité → Taille du texte. Augmenter à la taille maximale. Vérifier que le texte de **chaque page** s'agrandit (avant : ignoré car `fixedSize`).
- [ ] **Écran Activité Stremio** (Places.swift) : titres de jours (« Aujourd'hui », « Hier »…), état vide « What you watch shows here. »
- [ ] **Overlay de sortie** : double-appui Back sur l Accueil → « Press Back again to leave » lisible et bien dimensionné.
- [ ] **Notice deep link** : déclencher un deep link invalide → message et bouton OK lisibles.
- [ ] **PageTitle** (écran Activité) : titre « Activity » en grand, gras, lisible.
- [ ] **SeasonPosterPicker** (fiche détail Stremio) : nom de saison sous le poster, lisible.
- [ ] **SoftPillStyle** (bouton OK de la notice deep link) : texte lisible, focus visible.

---

## 2. Focus — anneau blanc systématique (commit `768b4eb`)

> Notes LOT 3.6 (30/12/2026) et LOT 4.6 (31/12/2026) : le descriptif historique ci-dessous cite `MediaMenuRowStyle`/`MediaRowStyle`, supprimés depuis (LOT 3.4, sous-lot A8), ainsi que `MediaTextFieldStyle`/`YouTubeSearchBar`, supprimés sans consommateur dans le LOT 4.6 A1 ; les cases actives ont été mises à jour en conséquence. `.card` natif n'est plus utilisé (cartes nues `.borderless` + `.hoverEffect`).

**Changement** : `EnglobedTheme.ring` retourne désormais du blanc au lieu de suivre l accent personnalisé. Tous les anneaux de focus custom (MediaButtonStyle, MediaMenuRowStyle, MediaRowStyle, MediaTextFieldStyle, SoftPillStyle/focusLift) sont blancs.

- [ ] **Focus uniforme** : parcourir chaque univers. L anneau de focus doit être **blanc partout** — plus d anneau violet.
- [ ] **YouTube** : boutons (`MediaButtonStyle`) — focus blanc. Lignes de menu et de liste (`ListRow` ; ex-`MediaMenuRowStyle`/`MediaRowStyle`, supprimés le 30/12/2026 — LOT 3.4 A8) — focus blanc.
- [ ] **Champs de recherche** (`SearchView`, `YouTubeBrowserView`, `MusicView` via `.searchable`) : focus initial et retour au clavier/Siri Remote, navigation et annonces VoiceOver ; aucun anneau custom `MediaTextFieldStyle` n’est attendu.
- [ ] **Accent personnalisé** : Settings → Interface → changer l accent (ex. rouge, vert). Vérifier que :
  - [ ] Les **boutons, badges, barres de progression** prennent la couleur de l accent (inchangé).
  - [ ] L **anneau de focus reste blanc** (ne suit plus l accent).
- [ ] **SoftPillStyle** : focus blanc sur les boutons secondaires.
- [ ] **Cartes** (`.buttonStyle(.borderless)` + `.hoverEffect(.highlight)` sur l artwork — `.card` n est plus utilisé, LOT 3.6) : focus système **blanc** sur l artwork, texte sur le fond de page.

---

## 3. Découpes de fichiers — W4 (commits `8061e09`, `d674f34`, `d7c9675`)

**Changement** : les corps de méthodes comparés sont identiques aux blocs d’origine. La revue statique a corrigé quatre commentaires mal attachés ou perdus et documenté un cinquième sans toucher au modèle `PlayRequest` ; les quatre types support d’ImageCache sont internes (et non publics) car consommés depuis l’autre fichier. Les risques restants couvrent la compilation, les diagnostics de concurrence et le comportement device, pas seulement un oubli de référence. Voir la [revue statique post-refactoring](audits/post-refactoring-static-review.md).

- [ ] **Lecture VOD Stremio** : lancer une vidéo, pause, seek avant/arrière, sous-titres, chapitres, fermeture.
- [ ] **Lecture live IPTV** : zapping (Up/Down), bandeau zap, navigateur de chaînes, chaîne précédente.
- [ ] **Retry de lecture** : simuler une erreur de flux (couper le réseau) → écran d erreur → Retry fonctionne.
- [ ] **Retry YouTube** : lire une vidéo YouTube, couper le réseau, Retry → re-résolution et lecture.
- [ ] **Images** : parcourir les catalogues (Stremio, YouTube, Music, IPTV, Twitch). Vérifier que les images se chargent, sont mises en cache, et qu il n y a pas de placeholder gris persistant.
- [ ] **PlayFlow** : lancer une lecture depuis une fiche détail (choix de version), depuis une carte (lecture directe), depuis « Continuer à regarder » (reprise).

---

## 4. Liquid Glass — Phases 1E/1F (jamais recettées)

- [ ] **Panneaux du lecteur** : ouvrir chaque panneau (Audio, Sous-titres, Chapitres, Épisodes, Sync). Verre `.regular` lisible, contenu contrasté.
- [ ] **Transport du lecteur** : `GlassEffectContainer` autour des contrôles. Pas d artefact visuel, pas de verre superposé.
- [ ] **Mini-lecteur Music** : capsule verre lisible sur fond clair et fond sombre.
- [ ] **Transitions `.materialize`** : apparition/disparition des contrôles du lecteur, mini-lecteur, panneaux. Fluides, pas de clignotement.
- [ ] **Reduce Transparency** : Réglages → Accessibilité → Réduire la transparence. Toutes les surfaces verre deviennent **opaques `#1C1F25`**. Vérifier chaque overlay.
- [ ] **Increase Contrast** : Réglages → Accessibilité → Augmenter le contraste. Bordures renforcées visibles.
- [ ] **Reduce Motion** : Réglages → Accessibilité → Réduire les animations. Transitions réduites, focus sans animation de scale.

---

## 5. Navigation Shell — Phase 2A (à valider)

- [ ] **Sidebar** : naviguer entre les 9 onglets (Recherche, Accueil, Découvrir, Direct, Vidéos, Musique, Twitch, Compte, Réglages). Transition fluide.
- [ ] **Retour (Back)** depuis chaque onglet racine → retour à l Accueil.
- [ ] **Double Back** sur Accueil → confirmation de sortie (si `preventAccidentalExit` activé).
- [ ] **Mini-lecteur Music** : lancer une musique, changer d onglet. Le mini-lecteur reste visible en bas. **Point bloquant R3** : vérifier la coexistence `TabView` + `safeAreaInset`.
- [ ] **Deep links** : ouvrir un lien Top Shelf. Vérifier l ouverture du bon contenu.
- [ ] **Restauration de navigation** : quitter et relancer l app. Vérifier la restauration de l onglet et de la position.
- [ ] **Focus transfers** : sidebar → contenu (droite), contenu → sidebar (gauche). Le focus doit être visible et prévisible.

---

## 6. Univers — validation fonctionnelle

### Stremio
- [ ] Accueil : rails Continue watching / Next up / catalogues défilent.
- [ ] Découvrir, Catalogues, Favoris : chargement, focus, ouverture.
- [ ] Fiche détail : hero, saisons, épisodes, casting.
- [ ] Versions : panneau, sélection, lecture.
- [ ] Recherche : résultats, focus, lecture.
- [ ] Connexion QR : affichage, pairing.

### IPTV
- [ ] Direct : grille de chaînes, logos, focus.
- [ ] Guide EPG (UIKit) : navigation temporelle, détails programme.
- [ ] Zapping : debounce, bandeau, chaîne précédente.
- [ ] Gros catalogue (>400 chaînes) : fluidité du fenêtrage.

### YouTube
- [ ] Accueil, Abonnements, Explorer, Bibliothèque.
- [ ] Recherche : suggestions, filtres, résultats.
- [ ] Fiche vidéo : Up next, lecture.
- [ ] **Double chemin legacy/roadmap** : vérifier quel rendu est actif sur chaque écran (voir `docs/youtube-dual-path-analysis.md`).

### YouTube Music
- [ ] Accueil, Explorer, Recherche, Bibliothèque.
- [ ] Lecture : transport, file d attente, Now Playing.
- [ ] Mini-lecteur : contrôles, ouverture Now Playing.
- [ ] Paroles : affichage, synchronisation.

### Twitch
- [ ] Following / Recommended / Categories.
- [ ] Lecture live : qualité, chat.
- [ ] Device Flow : QR, liaison.

### Paramètres
- [ ] 11 pages : navigation, modification de réglages, persistance.
- [ ] Pairing QR (TMDB, IPTV).
- [ ] Diagnostic YouTube.

---

## 7. Accessibilité

- [ ] **Dynamic Type extrême** : taille maximale sur chaque écran. Pas de texte tronqué illisible.
- [ ] **VoiceOver** : activer, parcourir les cartes, boutons, badges. Labels corrects.
- [ ] **Reduce Motion** : pas d animations de focus, transitions réduites.
- [ ] **Reduce Transparency** : surfaces opaques partout.
- [ ] **Increase Contrast** : textes et bordures renforcés.
- [ ] **Lisibilité à distance** (3 mètres) : textes secondaires lisibles.

---

## 8. Consignation des résultats

Après la recette, consigner dans `docs/validation.md` :
- [ ] SHA du build recetté.
- [ ] Versions Xcode / tvOS.
- [ ] Résultat de chaque section ci-dessus (✅ / ❌ / ⚠️ avec notes).
- [ ] Tout crash ou comportement inattendu observé.
