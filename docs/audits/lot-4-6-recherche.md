# LOT 4.6 — Recherche : audit statique et architecture transverse

> **Date :** 31 décembre 2026<br>
> **Base :** `main` @ `41829ab2572d06e6fc0589df75602afc86e5253b` (LOT 4.5 intégré et poussé)<br>
> **Statut :** `IMPLEMENTED` (documentaire — inventaire, architecture cible et propositions) + `STATICALLY_REVIEWED` + `NOT_RUN` (compilation, tests, recette Apple TV).<br>
> **Code Swift modifié :** aucun. Toute correction issue des constats ci-dessous nécessite un arbitrage utilisateur (roadmap §3.1, étape 5) puis une recette Phase 6.

## 0. État Git initial

- Branche `main`, HEAD `41829ab` identique à `origin/main` après fetch (LOT 4.5 poussé dans cette session, commit `41829ab`).
- Working tree propre au démarrage du lot ; aucune modification existante écrasée.
- Pas d'`AGENTS.md` dans le dépôt ; consignes lues dans `CLAUDE.md` ; roadmap canonique `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` relue intégralement ; registre des risques et `docs/validation.md` relus ; audit précédent lié à la recherche lu : `docs/audits/stremio-phase-2c-g1-followup.md` (correctif G1 Search/Versions du 29/12/2026).
- Aucune seconde roadmap créée ; la source de vérité reste `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md`.

## 1. Périmètre audité

Fichiers lus intégralement ou par extraits ciblé avec revérification lexicale repo-wide :

- **Écran transversal (shell)** : `TV/Sources/SearchView.swift` (161 l.), `TV/Sources/SearchView+Results.swift` (186 l.), point d'entrée `TV/Sources/MainViewContent+Navigation.swift:83`.
- **Univers YouTube** : `TV/Sources/YouTubeBrowserView.swift`, `TV/Sources/YouTubeStore.swift`, `TV/Sources/YouTubeBrowserContentView.swift`, `TV/Sources/YouTubeSearchBar.swift`, `TV/Sources/YouTubeSearchFiltersView.swift`, `TV/Sources/YouTubeSearchAuxiliaryView.swift`, `TV/Sources/YouTubeSearchFilter+Title.swift` ; package `Packages/YouTubeKit/Sources/YouTubeKit/YouTubeSearchClient.swift`, `YouTubeSearchParser.swift`, `YouTubeSearchQuery.swift`, `YouTubeSearchFilter.swift`, `YouTubeSearchSuggestionClient.swift`, `YouTubeSearchSuggestionParser.swift`, `YouTubeDiscoveryClient.swift`.
- **Univers YouTube Music** : `TV/Sources/MusicView.swift` (§ recherche), `TV/Sources/MusicStore.swift` ; package `Packages/YouTubeMusicKit/Sources/YouTubeMusicKit/YouTubeMusicClient.swift`, `YouTubeMusicModels.swift` (`MusicSearchFilter`, `MusicSearchPage`), `YouTubeLocalSearchHistory.swift`, `YouTubeLocalSnapshot.swift`, `YouTubeLocalSnapshot+Updates.swift` ; `TV/Sources/YouTubeLocalDataCenter.swift`.
- **Moteurs Stremio / IPTV / Twitch** : `Packages/StremioKit/Sources/StremioKit/LiveCatalogService.swift` (§ search), `Packages/StremioKit/Sources/StremioKit/AddonResult.swift` (`CatalogSearchOutcome`), `TV/Sources/IPTVStore+Catalog.swift` (§ searchChannels), `Packages/TwitchKit/Sources/TwitchKit/TwitchService.swift` (§ search).
- **Design System et réglages** : `TV/Sources/DesignSystem/SectionPills.swift`, `TV/Sources/DesignSystem/MediaTextFieldStyle.swift`, `TV/Sources/Preferences.swift` (`combineSearch`), `TV/Sources/SettingsView+Interface.swift`.

Hors périmètre : modification de code, recette device, univers Twitch (restriction du dépôt — lecture seule pour l'inventaire), autres lots.

## 2. Inventaire des moteurs de recherche (5 moteurs, 3 écrans)

| # | Moteur | Implémentation (preuve) | Source de données | Écran consommateur |
|---|---|---|---|---|
| M1 | **Catalogues Stremio (addons)** | `LiveCatalogService.search(query:addons:)` (`LiveCatalogService.swift:319`) → `CatalogSearchOutcome` (`AddonResult.swift:104-129`) | Distante, addons installés, couplages addon/catalogue | Shell `SearchView` (`SearchView.swift:98-100`) |
| M2 | **IPTV local** | `IPTVStore.searchChannels(matching:limit:)` (`IPTVStore+Catalog.swift:64-77`) | **Locale** : catalogue déjà en mémoire, zéro fetch réseau (`SearchView.swift:145-146`), sous-chaîne insensible à la casse, minimum 2 caractères (`:66`), plafond 40 | Shell `SearchView` (`SearchView.swift:100,146-151`) |
| M3 | **Twitch Helix** | `TwitchService.search(query:limit:liveOnly:)` (`TwitchService.swift:89-101`) | Distante Helix ; **compte lié requis** (`:91`), erreur avalée silencieusement → `[]` (`SearchView.swift:153-160`) | Shell `SearchView` (`SearchView.swift:100`) |
| M4 | **YouTube InnerTube** | `YouTubeDiscoveryClient.searchPage(_:continuation:limit:filter:)` (`YouTubeDiscoveryClient.swift:63-83`) | Distante InnerTube ; **pagination par continuation** (`:73-75`) ; filtres `YouTubeSearchFilter` all/videos/channels/playlists (`YouTubeSearchFilter.swift`) ; suggestions distantes `suggestqueries.google.com` (`YouTubeSearchSuggestionClient.swift`) ; historique local 50 requêtes (`YouTubeLocalSearchHistory.swift:5`) | `YouTubeBrowserView` section `.search` via `YouTubeStore.search` (`YouTubeStore.swift:158-186`) |
| M5 | **YouTube Music InnerTube** | `YouTubeMusicClient.search(_:filter:)` (`YouTubeMusicClient.swift:135-142`) → `MusicSearchPage(shelves:)` (`YouTubeMusicModels.swift:308-318`) | Distante InnerTube ; filtres `MusicSearchFilter` all/songs/videos/albums/artists/playlists (`YouTubeMusicModels.swift:286-302`) ; **sans pagination, sans suggestions, sans historique** | `MusicView` section `.search` via `MusicStore.search` (`MusicStore.swift:192-210`) |

### Écrans et mécanismes transverses

- **Shell `SearchView`** (onglet `.search`, `MainViewContent+Navigation.swift:83`) : champ natif `.searchable` (`SearchView.swift:40`), recherche **au fil de la frappe** (`.task(id: term)`, `:44`), debounce **500 ms** (`:84`), minimum **2 caractères** (`:75`), annulation par génération `UInt64` (`:19`), SWR (les résultats précédents restent affichés pendant la frappe, `:86-88`), fusion des 3 moteurs dans `[Item]` normalisé (`:114` : IPTV en tête, puis Stremio décoré par la bibliothèque, puis Twitch), préfetch des logos IPTV (`:126-140`), gestion riche des échecs partiels Stremio (`:116-124`, contrats G1).
- **YouTube `YouTubeBrowserView`** : champ natif `.searchable` posé par `searchableContent` (`YouTubeBrowserView.swift:108-118`), recherche **au submit** (`.onSubmit(of: .search)`, `:114,128-130`), suggestions **au fil de la frappe** avec debounce **300 ms** (`YouTubeStore.swift:188-210`, sleep `:196`), filtres par `SectionPills` (`YouTubeSearchFiltersView.swift:8-19`), suggestions + historique dans `YouTubeSearchAuxiliaryView`, résultats rendus par le composant mutualisé `YouTubePageContentView` avec pagination (`YouTubeBrowserContentView.swift:34-49`, `loadMore`/`continuation` dans `YouTubeStore`). État vide dédié (`:27-33`).
- **Music `MusicView`** : `TextField` **inline** (pas `.searchable`) avec `.textFieldStyle(.automatic)` (`MusicView.swift:239-246`), recherche **au fil de la frappe**, debounce **350 ms** (`MusicStore.swift:192-210`, sleep `:206`), annulation par génération `Int` (`:56,196-197`), filtres par `SectionPills` (`MusicView.swift:248-258`), résultats en étagères `MusicShelfRow` (`:283-291`), états via `EnglobedMessageStateView`/`EnglobedSkeletonView`/`MusicErrorRow` (`:264-281`).

## 3. Constats (preuves fichier:ligne)

| ID | Constat | Preuve | Gravité proposée |
|---|---|---|---|
| **C1** | **Code mort en chaîne** : `YouTubeSearchBar` (42 l.) n'a **aucun consommateur** repo-wide (définition seule, `YouTubeSearchBar.swift:3`) ; la saisie YouTube réelle est le `.searchable` natif (`YouTubeBrowserView.swift:113`). `MediaTextFieldStyle` + modificateur `.mediaTextField` (`MediaTextFieldStyle.swift:3,28-29`) n'ont pour **unique** consommateur ce `YouTubeSearchBar` mort (`:18`) → mort transitivement. `YouTubeSearchClient` (`YouTubeSearchClient.swift:3`) et `YouTubeSearchParser` n'ont **aucun consommateur de production** : seuls `YouTubeSearchTests.swift:94-125` et le client mort (`:25`) les référencent ; la production passe par `YouTubeDiscoveryClient.searchPage`. | greps repo-wide exhaustifs (définition + tous patterns d'appel, y compris `textFieldStyle`) | P3 — dette, précédent de suppression A8 du LOT 3.4 |
| **C2** | **Debounce dupliqué à 3 valeurs** : 500 ms (`SearchView.swift:84`), 300 ms (`YouTubeStore.swift:196`), 350 ms (`MusicStore.swift:206`) — trois constantes sans source commune. | lecture des 3 fichiers | P3 |
| **C3** | **Pattern d'annulation par génération dupliqué 3 fois** avec types différents : `UInt64` (`SearchView.swift:19`), `Int` (`YouTubeStore.swift:29`, `MusicStore.swift:56`) ; même logique de garde `generation == searchGeneration` répétée dans chaque `performSearch`/`runSearch`. | lecture des 3 stores/vues | P3 |
| **C4** | **Seuil minimal de requête incohérent** : 2 caractères pour le shell (`SearchView.swift:75`) et l'IPTV (`IPTVStore+Catalog.swift:66`), 1 caractère (non vide) pour YouTube (`YouTubeSearchQuery.normalized`, `YouTubeSearchQuery.swift`) et Music (`MusicStore.swift:199-203`). | lecture croisée | P3 — UX |
| **C5** | **Mécanismes de saisie et de déclenchement hétérogènes** : `.searchable` natif (shell `:40`, YouTube `YouTubeBrowserView.swift:113`) vs `TextField` inline (Music `MusicView.swift:239`) ; déclenchement au fil de la frappe (shell, Music) vs au submit (YouTube, suggestions exceptées). Le point Music était déjà signalé roadmap §2.5 (« comparer son UX au composant système avant toute migration »). | lecture croisée | P2 — coherence UX, recette requise |
| **C6** | **Modèles de résultats non unifiés entre univers** : le shell normalise en `[Item]` via des ponts (`StremioLibraryBridge.decorate`, `TwitchItemBridge.streamItem`, `SearchView.swift:106-114`) ; YouTube utilise `YouTubeDiscoveryItem`/`YouTubeDiscoveryPage` ; Music utilise `MusicSong`/`MusicCollection`/`MusicSearchPage`. Pas de protocole commun de résultat de recherche. | lecture croisée | P3 — structurel, ne pas forcer l'abstraction |
| **C7** | **Gestion d'erreurs aux sémantiques différentes** : `CatalogSearchOutcome` riche (échec total/partiel/vide, annulations exclues, `AddonResult.swift:121-129`) vs `YouTubeLoadPhase` + `YouTubeDiscoveryErrorMessage` vs `Phase` Music + `MusicErrorMessage` ; Twitch avale toute erreur en `[]` silencieux (`SearchView.swift:153-160`) — un échec Twitch est indistinguable d'un « aucun résultat ». | lecture croisée | P2 — observabilité (lien LOT 5.3) |
| **C8** | **Titres de filtres dupliqués** : mapping `YouTubeSearchFilter` → titre dans `YouTubeSearchFilter+Title.swift` vs fonction locale `filterTitle` dans `MusicView.swift:295-300` pour `MusicSearchFilter` ; le composant de pilules `SectionPills` (`SectionPills.swift:3`) est en revanche bien mutualisé. | lecture croisée | P3 |
| **C9** | **États de chargement non homogènes** : `RefonteSkeletonGrid` (shell, `SearchView+Results.swift:89`) vs phases de `YouTubePageContentView` (YouTube) vs `EnglobedSkeletonView(style: .row)` (Music, `MusicView.swift:271-272`). Les états vides utilisent en revanche tous `EnglobedMessageStateView` (mutualisé). | lecture croisée | P3 — lien RP-21/A5 |

**Points vérifiés conformes (sans correction)** : normalisation de requête mutualisée `YouTubeSearchQuery.normalized` utilisée par 5 fichiers de production (`YouTubeStore.swift:159`, `YouTubeDiscoveryClient.swift:69`, `YouTubeSearchSuggestionClient.swift`, `YouTubeSearchSuggestionParser.swift`, `YouTubeLocalSearchHistory.swift`) ; historique local borné à 50 avec déduplication (`YouTubeLocalSearchHistory.swift:5-25`) persisté dans le snapshot (`YouTubeLocalSnapshot.swift:21`, `YouTubeLocalSnapshot+Updates.swift:93`, `YouTubeLocalDataCenter.swift:212-216`) ; pagination YouTube par continuation avec garde de génération (`YouTubeStore.loadMore`) ; rendu de résultats YouTube mutualisé via `YouTubePageContentView` ; filtrage de résultats du shell par rails typés (`SearchView+Results.swift:41-44`) avec option `combineSearch` (`Preferences.swift:195`, réglage `SettingsView+Interface.swift:29`) ; contrats d'échecs partiels Stremio documentés et corrigés au G1 (`docs/audits/stremio-phase-2c-g1-followup.md`) ; labels d'accessibilité présents sur les trois champs de saisie ; `focusScope`/`focusSection` présents sur les trois écrans.

## 4. Analyse architecturale — cible proposée

**Principe directeur : réutiliser l'existant, ne pas créer d'abstraction sans bénéfice concret** (roadmap LOT 4.6 : « proposer une architecture sans couplage artificiel »).

### 4.1 Ce qui existe déjà et doit être réutilisé

- `YouTubeSearchQuery` (normalisation + clé de déduplication) : helper pur déjà mutualisé → **source unique à conserver** pour toute normalisation de requête.
- `SectionPills` : composant de filtres déjà mutualisé.
- `EnglobedMessageStateView` / skeletons : états vides/chargement déjà mutualisés (à homogénéiser, C9).
- Ponts de normalisation vers `Item` (`StremioLibraryBridge`, `TwitchItemBridge`, `IPTVStore.asMediaItem`) : pattern de normalisation déjà éprouvé au shell.
- `CatalogSearchOutcome` : sémantique d'échecs partiels la plus aboutie → **référence pour les autres moteurs**.

### 4.2 Architecture cible proposée (sans couplage artificiel)

1. **Socle de recherche partagé léger** (package `EnglobeDCore`, logique pure testable) : normalisation de requête (réutiliser `YouTubeSearchQuery` ou en extraire l'équivalent neutre), **debounce + annulation par génération mutualisés** (C2/C3 — un seul utilitaire `@MainActor` de type « recherche débouncée » consommé par les trois stores), seuil minimal de requête en constante nommée (C4). Bénéfice concret : supprime 3 duplications avérées, testable sans UI.
2. **Contrat de résultat de recherche minimal** (protocole ou enum de phase commun : `idle/loading/loaded/empty/partialFailure/totalFailure`) inspiré de `CatalogSearchOutcome`, **sans** forcer l'unification des modèles métier (`Item` vs `YouTubeDiscoveryItem` vs `MusicSong` restent distincts — C6 : l'abstraction complète n'apporterait pas de bénéfice démontré).
3. **Moteurs enfichables** : chaque moteur conserve son client (`LiveCatalogService`, `IPTVStore`, `TwitchService`, `YouTubeDiscoveryClient`, `YouTubeMusicClient`) derrière une signature commune `search(query:filter:) async -> RecherchePage` ; l'ajout d'une source = nouveau conforme, sans modifier les écrans.
4. **UI** : conserver les trois écrans actuels (chaque univers garde son identité, principe non négociable de la roadmap) ; harmoniser uniquement les mécanismes transverses (saisie, états, filtres) via les arbitrages A3–A5.
5. **Recherche transverse multi-univers dans le shell** (étendre `SearchView` à YouTube/Music) : **hors proposition** — décision produit lourde nécessitant un arbitrage explicite ; non recommandée dans ce lot.

### 4.3 Ce qu'il ne faut pas faire

- Ne pas créer de « SearchManager » global monolithique.
- Ne pas unifier les modèles de résultats métier (C6) sans besoin démontré.
- Ne pas toucher au client Twitch (restriction du dépôt) ; C7 volet Twitch = simple constat documenté.

## 5. Analyse UX/UI

- **Cohérence** : trois paradigmes de saisie/déclenchement coexistent (C5) ; l'utilisateur passe d'un « au fil de la frappe » (shell, Music) à un « submit » (YouTube) sans signal visuel de la différence.
- **Lisibilité/présentation** : résultats en rails typés + grille (shell), grille paginée (YouTube), étagères (Music) — adaptés à chaque univers, à préserver.
- **États** : vides mutualisés (conforme) ; chargement hétérogène (C9) ; erreur Twitch silencieuse (C7) → risque de « faux vide ».
- **Clavier/télécommande** : `focusScope` + `prefersDefaultFocus` sur les trois écrans ; dictée Siri documentée dans le `YouTubeSearchBar` mort (C1 — la note de dictée n'apparaît donc **nulle part** dans l'UI réelle, à vérifier en recette).
- **Accessibilité** : labels présents ; comportement VoiceOver des champs `.searchable` vs `TextField` à recetter Phase 6 (VD-08) ; squelettes de chargement soumis aux corrections LOT 4.8 (RP-26).
- **Design System** : `SectionPills`, `EnglobedMessageStateView`, tokens `EnglobedDesign` utilisés partout ; pas de littéral de focus détecté dans les fichiers de recherche.
- **Régressions potentielles à surveiller** lors de toute harmonisation : perte du SWR du shell (résultats conservés pendant la frappe), perte de la pagination YouTube, double déclenchement submit+frappe.

## 6. Corrections réalisées

**Aucune modification Swift.** Lot documentaire conforme à la fiche roadmap (verbes d'inventaire et de proposition). Les corrections nécessaires sont listées en arbitrages §7 — leur exécution sans accord utilisateur violerait la roadmap §3.1 (étape 5) et le précédent RP-15/A8.

## 7. Arbitrages en attente (propositions A1–A5)

- **A1 (C1)** : supprimer le code mort en chaîne — `YouTubeSearchBar.swift`, `MediaTextFieldStyle.swift` (et son modificateur), `YouTubeSearchClient.swift`, `YouTubeSearchParser.swift` — après revérification repo-wide des zéro-références (protocole identique à A8 du LOT 3.4 : types `internal`, inclusion Xcode par dossier, archives `docs/refonte-*` inchangées). **Sort à trancher pour `YouTubeSearchTests.swift`** : supprimer les tests du client mort ou les réécrire contre `YouTubeDiscoveryClient.searchPage` (recommandé : réécrire, la couverture de parsing reste utile). Conserver une note de dictée Siri quelque part si elle est jugé utile (actuellement portée par la vue morte).
- **A2 (C2/C3/C4)** : extraire dans `EnglobeDCore` un utilitaire de recherche débouncée (normalisation + debounce + génération + seuil minimal en constantes nommées) consommé par `SearchView`, `YouTubeStore`, `MusicStore` ; valeurs cibles à arbitrer (500/300/350 ms → valeur unique ? seuil 2 caractères partout ?). Tests unitaires purs ajoutés ; exécution Phase 6.
- **A3 (C5)** : arbitrer le paradigme cible de saisie — `.searchable` natif partout (recommandé, cohérent tvOS) vs conserver le `TextField` Music ; toute migration Music nécessite la comparaison UX déjà prescrite roadmap §2.5 et une recette.
- **A4 (C7/C9)** : aligner la sémantique d'erreurs sur le modèle `CatalogSearchOutcome` (distinguer échec / vide / partiel) et homogénéiser les états de chargement ; volet Twitch = documenter le silently-`[]` sans modifier `TwitchKit` (restriction).
- **A5 (architecture §4.2)** : arbitrer la création du socle partagé léger (point 1) et du contrat de phase commun (point 2) ; les points 3–5 restent des principes directeurs sans implémentation tant qu'un besoin concret n'est pas démontré.

## 8. Contrôles réellement exécutés (31/12/2026, sandbox)

- Greps repo-wide exhaustifs de consommateurs pour `YouTubeSearchBar`, `MediaTextFieldStyle`/`mediaTextField` (tous patterns), `YouTubeSearchClient`, `YouTubeSearchParser`, `YouTubeSearchQuery`, `YouTubeSearchSuggestionParser` — résultats consignés §3.
- Lecture intégrale des fichiers listés §1 ; revérification de chaque référence fichier:ligne citée.
- Recomptage : 5 moteurs, 3 écrans, 3 valeurs de debounce, 2 types de compteurs de génération.
- `git diff --check` : propre (aucun changement de code à contrôler — lot documentaire).
- Parité localisation et JSON : non affectés (aucune chaîne modifiée) — contrôles non relancés car sans objet ici.

**Non exécutés (`NOT_RUN`)** : compilation tvOS, type-check, six suites SPM (dont `YouTubeSearchTests`), recette Apple TV (clavier Siri Remote, focus, VoiceOver des trois champs), validation Bitrise. `swift`, `xcodegen`, `xcodebuild` absents du sandbox. Rien déclaré `PASSED`.

## 9. Validations différées

Inchangées et toujours reportées Phase 6 : génération `Package.resolved` racine (VD-11), compilation des deux variants, six suites SPM, build IPA, Bitrise, recette device (VD-05 à VD-10). S'y ajoute pour ce lot : recette UX comparée des trois paradigmes de saisie (A3) et recette VoiceOver des champs de recherche (VD-08).

## 10. Risques restants

- **RP-28 (créé, P2)** : constats C1–C9 du présent audit — dette de code mort en chaîne, duplications de mécanismes, hétérogénéité UX et d'erreurs ; corrections suspendues aux arbitrages A1–A5.
- RS-02/RS-04/RS-06 inchangés : aucune compilation ni recette sur le HEAD courant ; constats lexicaux uniquement.
- RS-08 (dérive documentaire) : la note roadmap §2.5 sur le « TextField custom » Music est confirmée mais précisée (C5) — à synchroniser lors de l'arbitrage A3.
- Risque de régression si A1 est exécuté sans réécriture des tests orphelins (`YouTubeSearchTests.swift`).

## 11. Prochaine étape de la roadmap

Arbitrage utilisateur A1–A5 (ce lot), puis dans l'ordre roadmap §5 : lots Phase 4 restants (`4.8` en attente de l'arbitrage « skeletons silencieux »), Phase 5 préparables statiquement (`5.3` observabilité — C7 y est rattaché ; `5.4` non-régression), puis Phase 6. **Ne pas enchaîner le lot suivant sans OK utilisateur** (CLAUDE.md « Un prompt à la fois »).
