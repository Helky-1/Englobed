# LOT 4.6 — Recherche : corrections A1–A5 et architecture transverse

> **Date :** 31 décembre 2026<br>
> **Base de l’audit initial :** `main` @ `41829ab2572d06e6fc0589df75602afc86e5253b`<br>
> **Base des corrections :** `1cd563d5cc031daea539f04714e3dc7761756952` (audit documentaire LOT 4.6 déjà intégré)<br>
> **Branche de travail :** `vibe/lot-4-6-search-4960dd`, sans commit ni push<br>
> **Statut :** `IMPLEMENTED` (corrections A1–A5) + `STATICALLY_REVIEWED` + `NOT_RUN` (compilation, tests Swift, CI et recette Apple TV).<br>
> **Preuves d’exécution locales :** contrôles de localisation, JSON et contrôles statiques listés §7. Elles ne valent ni compilation ni validation fonctionnelle.

## 1. État Git initial et précontrôles

- Au démarrage des corrections, la branche était `main`, HEAD et `origin/main` étaient identiques après fetch à `1cd563d5cc031daea539f04714e3dc7761756952`, et le working tree était propre.
- La mission indiquait que le LOT 4.6 documentaire était non commité et non poussé. L’état réel était différent : ce documentaire était déjà dans le commit poussé `1cd563d`. Le LOT 4.5 est dans le commit parent `41829ab`. Aucun changement local n’existait donc à préserver ou à écraser ; cet écart est consigné plutôt que de réécrire l’historique.
- Les corrections sont présentes sans commit sur `vibe/lot-4-6-search-4960dd`, créée depuis le même HEAD. Aucun push, merge ou commit n’a été effectué.
- Ont été lus intégralement : `CLAUDE.md`, les règles Cursor applicables, `README.md`, `docs/design-regles.md`, la roadmap canonique, le présent audit initial, `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` et `docs/validation.md`. Aucun `AGENTS.md` n’existe dans le dépôt.
- L’état du LOT 4.5 a été vérifié par `git show 41829ab`. Aucun fichier du LOT 4.5, lecteur ou playback n’apparaît dans le diff de ce lot.

## 2. Périmètre et constats initiaux

L’audit initial a inventorié **5 moteurs** — Stremio, IPTV local, Twitch, YouTube et YouTube Music — et **3 écrans** — `SearchView`, `YouTubeBrowserView` et `MusicView`. Les constats ci-dessous sont les constats **avant corrections**, et non l’état final.

| ID | Constat initial | Traitement final |
|---|---|---|
| C1 | `YouTubeSearchBar`, `MediaTextFieldStyle`, `YouTubeSearchClient` et `YouTubeSearchParser` sans consommateur de production ; tests du client ancien orphelins | **A1 corrigé** : suppressions après recherches repo-wide et réécriture des tests sur `searchPage` |
| C2 | Debounce dupliqué à 500/300/350 ms | **A2 corrigé** : mécanisme partagé, délais fonctionnels conservés |
| C3 | Annulation par génération dupliquée avec `UInt64`/`Int` | **A2/A5 corrigé** : jeton commun et annulation de la tâche précédente |
| C4 | Seuil minimal de 2 caractères au shell/IPTV contre 1 pour YouTube/Music | **Exception conservée et documentée** : les contrats de saisie propres aux moteurs ne sont pas uniformisés artificiellement |
| C5 | `.searchable` au shell/YouTube contre `TextField` inline dans Music ; submit YouTube contre frappe shell/Music | **A3 corrigé pour la saisie** : trois champs `.searchable` ; les déclenchements spécifiques sont conservés |
| C6 | Modèles de résultats métier distincts | **Statu quo volontaire** : aucun modèle de résultat unique imposé |
| C7 | Erreurs Twitch avalées en `[]`, sémantiques et présentations divergentes | **A4 corrigé sur les pertes démontrées** : erreurs IPTV/Twitch remontées, annulations distinguées, partiels conservés |
| C8 | Titres de filtres YouTube/Music dupliqués | **Statu quo volontaire** : types de filtres distincts ; `SectionPills` est déjà partagé et une abstraction supplémentaire n’apporte pas de bénéfice démontré |
| C9 | Skeletons de chargement adaptés à des grilles/rails différents | **Exceptions documentées** : les présentations restent spécifiques au layout ; les états pleins d’erreur réutilisent les composants communs |

Les points déjà conformes sont conservés : `YouTubeSearchQuery`, `CatalogSearchOutcome`, `SectionPills`, `EnglobedMessageStateView`, pagination YouTube par continuation, historique borné, SWR du shell, filtrage local IPTV et ponts de résultats existants.

## 3. Corrections réalisées

### 3.1 A1 — Nettoyage du code mort

Recherches effectuées dans tous les fichiers puis dans toutes les sources Swift pour les noms, appels, modificateurs, métatypes et références de tests. Les patterns de réflexion/injection (`NSClassFromString`, `Mirror`, selectors, résolution par nom, KVC) ont été examinés : aucune référence indirecte à ces composants n’a été trouvée. `project.yml` inclut les sources par dossier et les packages SPM incluent automatiquement leurs sources/tests ; aucun manifeste n’a besoin d’être modifié.

Fichiers supprimés :

- `TV/Sources/YouTubeSearchBar.swift` ;
- `TV/Sources/DesignSystem/MediaTextFieldStyle.swift` ;
- `Packages/YouTubeKit/Sources/YouTubeKit/YouTubeSearchClient.swift` ;
- `Packages/YouTubeKit/Sources/YouTubeKit/YouTubeSearchParser.swift`.

Les trois tests qui dépendaient du client/parser supprimé sont réécrits contre `YouTubeDiscoveryClient.searchPage` : ordre/déduplication/limites, requête trimmée et absence de réseau pour une requête vide. Les tests de filtre/continuation et d’append sans doublon sont conservés. La couverture de recherche n’a pas été supprimée.

L’aide de dictée portée par la vue morte est replacée dans `YouTubeSearchAuxiliaryView`, donc dans le parcours réel. Les catalogues de localisation sont inchangés et l’ensemble des clés `L(` littérales reste identique à la base : **928 avant / 928 après**.

**Réserve :** `YouTubeSearchClient` et `YouTubeSearchParser` étaient `public`, contrairement à la mention « internal » de l’audit initial. Leur inutilité est démontrée dans ce dépôt applicatif, pas pour un hypothétique consommateur externe à celui-ci. Si `YouTubeKit` doit devenir un SDK publié indépendamment, leur suppression nécessite un arbitrage d’API supplémentaire.

### 3.2 A2 — Debounce et annulation mutualisés

Nouveau socle `EnglobeDCore.SearchDebouncer`, `@MainActor`, sans dépendance SwiftUI :

- une seule tâche possédée par instance ;
- annulation de la tâche précédente à chaque `schedule` et sur `cancel()` ;
- `SearchDebounceToken` pour refuser les publications obsolètes après chaque suspension ;
- nettoyage de la tâche terminée sans effacer une tâche plus récente ;
- rappel faible du debouncer dans sa tâche, closures faibles vers les stores et annulation explicite aux transitions de cycle de vie.

| Écran / opération | Délai final | Déclenchement et seuil |
|---|---:|---|
| Shell `SearchView` | 500 ms | Au fil de la frappe, 2 caractères ; Retry immédiat (`.zero`) |
| YouTube, recherche | `.zero` | Au submit, requête normalisée non vide ; pas de debounce ajouté |
| YouTube, suggestions | 300 ms | Au fil de la frappe, canal indépendant de la recherche |
| Music, recherche | 350 ms | Au fil de la frappe, requête trimmée non vide |
| Music, changement de filtre | `.zero` | Nouvelle recherche immédiate qui supplante la précédente |

Le shell annule à la disparition. Music annule à la disparition et lorsque la place devient inactive. Les suggestions YouTube sont annulées à la disparition, à l’inactivation, au changement de section et au submit. La recherche YouTube et sa pagination partagent le même jeton ; les suggestions ont leur propre instance pour ne pas annuler la recherche.

### 3.3 A3 — Harmonisation de la saisie

- `SearchView` et `YouTubeBrowserView` conservent leur `.searchable` natif et leur focus existant.
- `MusicView` remplace le `TextField` inline par `.searchable`, avec `.searchFocused` et `.defaultFocus` pour le focus initial.
- La recherche Music reste **au fil de la frappe** ; YouTube reste **au submit**. Cette exception évite un double déclenchement submit+frappe et préserve suggestions, historique et pagination.
- Les filtres, l’historique, les suggestions, les seuils et les layouts de résultats sont conservés. L’aide de dictée est visible dans le parcours YouTube réel.

Le comportement effectif du focus initial, du retour de focus, du clavier, de la Siri Remote et de VoiceOver n’est pas observable dans ce sandbox : recette device obligatoire, statut `NOT_RUN`.

### 3.4 A4 — Harmonisation des erreurs sans fusion des contrats

**Shell :**

- les erreurs et avertissements sont des collections, donc un échec Stremio ne masque plus un échec IPTV/Twitch et inversement ;
- `CatalogSearchOutcome` reste le contrat Stremio : absence de source, vide réel, échec total, succès partiel et annulations non affichables ;
- IPTV expose désormais dans la recherche ses `loading`, `error` et `providerErrors` existants : chargement local signalé, erreur de catalogue affichée et erreurs de fournisseurs visibles comme partiels ;
- Twitch ne retourne plus silencieusement `[]` sur erreur : le shell distingue réseau, fournisseur et annulation, et conserve les messages typés existants (session, rate limit, configuration) ;
- un échec sans résultat produit une erreur ; un échec avec résultats d’autres sources produit une notice partielle ; une annulation n’est pas présentée comme une panne.

**YouTube :** les erreurs transport/HTTP/réponse invalide restent distinctes. Une recherche interrompue affiche le message d’annulation existant au lieu d’un skeleton indéfini. Les erreurs de pagination restent inline avec les résultats déjà présents.

**Music :** `MusicError.cancelled` rejoint `CancellationError` et ne devient plus un échec. L’état idle distingue saisie initiale et recherche interrompue avec les messages existants. Une erreur de recherche utilise `EnglobedMessageStateView` avec Retry ; les erreurs partielles d’Explorer et les autres contrats Music sont inchangés.

**Présentation :** les états pleins réutilisent `EnglobedMessageStateView`, les erreurs inline du shell `MediaErrorView`, et les variantes YouTube/Music déjà spécialisées sont conservées lorsque leur contrat ou layout diffère. Aucun échec n’est volontairement converti en liste vide sans information.

### 3.5 A5 — Socle architectural partagé

L’architecture finale ajoute uniquement le debounce/jeton dont la duplication et la testabilité démontraient le besoin. Elle réutilise :

- `YouTubeSearchQuery` pour la normalisation YouTube ;
- `CatalogSearchOutcome` pour Stremio ;
- les phases `YouTubeLoadPhase` et `MusicStore.Phase` pour leurs univers ;
- `EnglobedMessageStateView`, `MediaErrorView`, `YouTubeInlineErrorView`, `MusicErrorRow` et les skeletons existants selon le contexte ;
- les modèles `Item`, `YouTubeDiscoveryPage` et `MusicSearchPage`, qui restent distincts.

Aucun `SearchManager` monolithique, aucun protocole de résultat métier commun, aucune signature de moteur imposée et aucune couche de plugins n’ont été ajoutés.

## 4. Fichiers Swift modifiés

**Créés (2) :**

- `Packages/EnglobeDCore/Sources/EnglobeDCore/SearchDebouncer.swift` ;
- `Packages/EnglobeDCore/Tests/EnglobeDCoreTests/SearchDebouncerTests.swift`.

**Modifiés (9) :**

- `TV/Sources/SearchView.swift` ;
- `TV/Sources/SearchView+Results.swift` ;
- `TV/Sources/MusicStore.swift` ;
- `TV/Sources/MusicView.swift` ;
- `TV/Sources/YouTubeStore.swift` ;
- `TV/Sources/YouTubeBrowserView.swift` ;
- `TV/Sources/YouTubeBrowserContentView.swift` ;
- `TV/Sources/YouTubeSearchAuxiliaryView.swift` ;
- `Packages/YouTubeKit/Tests/YouTubeKitTests/YouTubeSearchTests.swift`.

**Supprimés (4) :** listés §3.1.

Documents mis à jour : les quatre documents obligatoires (`docs/audits/lot-4-6-recherche.md`, roadmap, registre des risques, `docs/validation.md`) et les références courantes au composant supprimé dans `docs/design-system-components.md`, `docs/design-system-foundation.md` et `docs/recette-phase2.md`. Les archives historiques `docs/refonte-*` et les audits datés ne sont pas réécrits.

## 5. Tests ajoutés ou adaptés

### Ajoutés dans `SearchDebouncerTests.swift` — 3 tests, `NOT_RUN`

1. `searchDebouncerRunsOnlyLatestScheduledOperation` : seule la dernière opération planifiée s’exécute et son jeton reste valide après achèvement.
2. `searchDebouncerCancelPreventsPendingOperation` : `cancel()` invalide le jeton et empêche le déclenchement.
3. `searchDebouncerRejectsStaleResultAfterNewSchedule` : une opération déjà commencée ne publie pas son résultat obsolète après une nouvelle planification. Les continuations MainActor synchronisent le test au lieu de supposer un ordre de démarrage.

### Réécrits dans `YouTubeSearchTests.swift` — 3 tests, `NOT_RUN`

1. `discoverySearchPreservesOrderDeduplicatesAndLimits` ;
2. `discoverySearchPostsTrimmedQueryAndAppliesLimit` ;
3. `discoverySearchDoesNotCallNetworkForEmptyQuery`.

Les tests existants `discoverySearchAddsTypeFilterOnlyToInitialPage` et `searchPagesAppendWithoutDuplicateIdentity` sont conservés. Les suites Stremio couvrent déjà vide/échec total/partiel/annulation ; YouTubeMusicKit couvre déjà filtres, erreurs transport/HTTP, succès vide et succès partiel d’Explorer. Ces suites existantes n’ont pas été exécutées ici.

Les stores et vues tvOS (agrégation IPTV/Twitch, focus `.searchable`, messages d’annulation et présentation des erreurs) n’ont pas de cible de tests applicatif exécutable dans cet environnement : leurs scénarios restent à exécuter en Phase 6, sans simulation de résultat.

## 6. Architecture finale retenue

```text
SwiftUI SearchView / YouTubeBrowserView / MusicView
    │ saisie .searchable et cycle de vie
    ▼
Stores ou état local des écrans
    │ SearchDebouncer + SearchDebounceToken (EnglobeDCore)
    ▼
Clients et contrats métier existants
    ├── CatalogSearchOutcome (Stremio)
    ├── IPTVStore loading/error/providerErrors + recherche locale
    ├── TwitchService.search throws + outcome UI réseau/fournisseur/annulation
    ├── YouTubeDiscoveryClient.searchPage + YouTubeLoadPhase
    └── YouTubeMusicClient.search + MusicStore.Phase
    │
    ▼
Présentation spécialisée des résultats + composants d’états existants
```

La séparation interface/logique est renforcée sans unifier les modèles métier. L’ajout futur d’un moteur devra réutiliser le debounce et les composants d’état seulement lorsque ses contrats le permettent.

## 7. Contrôles réellement exécutés

- `python3 scripts/localization/build.py --check-youtube` : **réussi, 364 clés / 15 catalogues**.
- `python3 -m json.tool scripts/localization/tv-strings.json` : **réussi**.
- Comparaison des clés `L(` littérales entre HEAD et working tree : **928 / 928**, aucun ajout ni disparition.
- `git diff --check` et `git diff --cached --check` : **propres**.
- Recherches repo-wide : zéro référence Swift restante aux quatre symboles supprimés et aux anciens `searchGeneration`/`searchTask` du périmètre.
- Vérification des délais : 500/300/350 ms et `.zero` aux emplacements documentés §3.2.
- Contrôle lexical des délimiteurs sur les fichiers Swift modifiés/créés : équilibres `{}`, `()` et `[]` constatés ; **ce contrôle n’est pas un type-check**.
- Scan des lignes ajoutées : aucun motif de credential, clé privée, cookie, `visitorData`, URL signée ou marqueur de conflit détecté.
- Revue du diff par parcours et vérification des consommateurs de `SearchResultsGrid`, des appels de stores et des références documentaires courantes.
- Aucun fichier LOT 4.5/lecteur/playback dans le diff ; aucun changement de manifeste de dépendance, de `project.yml`, de TwitchKit ou de catalogue de localisation.

## 8. Tests et validations `NOT_RUN`

- `swift test --package-path Packages/EnglobeDCore` ;
- `swift test --package-path Packages/YouTubeKit` ;
- `swift test --package-path Packages/YouTubeMusicKit` ;
- `swift test --package-path Packages/StremioKit` ;
- `swift test --package-path Packages/IPTVKit` ;
- `swift test --package-path Packages/TwitchKit` ;
- type-check Swift, concurrence stricte et compilation app/Top Shelf des deux variants ;
- `xcodegen generate`, build IPA et CI Bitrise/GitHub Actions ;
- tests des stores/vues tvOS et scénarios réseau réels ;
- recette Apple TV : focus initial/retour, filtres, clavier, Siri Remote, VoiceOver, Dynamic Type, chargement/vide/erreur/partiel/annulation et lisibilité de l’aide de dictée.

`swift`, `xcodebuild` et `xcodegen` sont absents du sandbox. Aucun de ces éléments n’est déclaré `PASSED`.

## 9. Risques résiduels et limitations

- **RS-02/RS-04/RS-05** : les signatures SDK, l’isolation MainActor, les initialiseurs et les nouveaux tests ne sont pas confirmés par compilation/exécution.
- **RS-06/VD-07/VD-08** : `.searchable` Music, `.defaultFocus`, retour de focus et VoiceOver doivent être recettés sur Apple TV ; un conflit de focus avec `SectionPills` n’est pas exclu statiquement.
- Le shell signale le chargement IPTV présent au moment de la requête mais ne s’abonne pas à une fin de chargement ultérieure ; un Retry reste nécessaire pour actualiser cette source dans ce parcours.
- Les messages réseau Twitch utilisent `URLError.localizedDescription`, déjà localisée par le système ; leur contenu exact dépend de l’erreur et doit être recetté sans journaliser d’URL ou de credential.
- La visibilité `public` des deux types YouTube supprimés laisse un risque d’API externe non mesurable, décrit §3.1.
- Les délais et seuils différents, les skeletons spécialisés et les titres de filtres distincts sont des choix assumés, pas des corrections oubliées.
- RP-28 reste ouvert jusqu’aux preuves de compilation, tests et recette ; aucun statut historique n’est transformé en `PASSED` sans exécution.

## 10. Prochaine étape

Faire relire le diff non commité, puis exécuter en Phase 6 les six suites, la compilation des deux variants et la recette des trois recherches. Ne pas commencer le LOT 5.3 dans cette mission. Tout arbitrage supplémentaire sur la publication externe de `YouTubeKit` ou sur le focus Music doit être tranché avant de modifier davantage le périmètre.
