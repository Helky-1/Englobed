# LOT 2.2 — Refactoring des fichiers volumineux

**Date : 30 décembre 2026 — Branche `vibe/lot-2-2-refactoring-82a11d` (base `806e649`).**
**Statut : `IN_PROGRESS` — 2 increments statiques livrés (non commités), 4 fichiers de production restants. Aucun test exécuté (`NOT_RUN`).**

Périmètre roadmap : 6 fichiers > 500 lignes. Méthode imposée par l'absence de compilation (risque RS-05, P1) : découpages **ancrés sur le contenu** (jamais sur des numéros de ligne supposés), assertions de frontières, puis **preuve d'intégrité exhaustive** par comparaison du multiset des lignes de contenu avant/après (toute perte, duplication ou modification y serait détectée), unicité des définitions top-level dans le target, et respect des scopes `private`.

---

## Increment 1 — `StremioKitTests.swift` (737 → 395 lignes) ✅ statique

**Constat d'analyse** : les helpers « home » (`catalogMetasJSON`, `homeCatalogFixture`, `isolatedCatalogCache`, `homeCatalogService`, `YieldGate`, `HomeRowLog`, `HomeCatalogHTTPStub`) n'étaient pas seulement utilisés par ce fichier : ils sont **partagés par 4 fichiers de tests** (`StremioKitTests.swift`, `AddonResultTests.swift`, `HomeCatalogFetchPolicyTests.swift`, `CatalogSearchTests.swift`). Les héberger dans un fichier de tests les rendait implicites.

**Découpe réalisée** (déplacements purs, aucun code réécrit) :

| Fichier | Lignes | Contenu |
|---|---|---|
| `StremioKitTests.swift` | 737 → **395** | imports + `private func fixture` + 19 tests de décodage/logique |
| `HomeCatalogTestSupport.swift` (nouveau) | **181** | `// MARK: - Home SWR` + les 7 helpers partagés (internes, même module) |
| `HomeRowsStreamTests.swift` (nouveau) | **171** | 5 tests `homeRowsStream*` + `private func collectHomeRows` |

**Vérifications statiques exécutées** :
- Intégrité : **657 lignes de contenu avant = 657 après, multiset identique** (hors imports) ;
- Tests preserved : 19 + 5 = **24 `@Test`** (compte initial 24) ;
- Chaque symbole top-level défini **exactement une fois** dans le target ;
- Scopes `private` : `fixture()` absent des nouveaux fichiers ; `collectHomeRows` uniquement dans `HomeRowsStreamTests.swift` (1 déf + 4 appels) ;
- Références croisées des 3 autres fichiers de tests : symbols internes déplacés **dans le même module** → visibilité inchangée ;
- Cible SPM `StremioKitTests` sans restriction `sources:` → nouveaux fichiers inclus automatiquement ; ressources `Fixtures` inchangées ;
- `git diff --check` OK.

## Increment 2 — `YouTubeResolverTests.swift` (542 → 282 lignes) ✅ statique

**Constat d'analyse** : `MockHTTP` (actor), `json`, `client`, `videoID`, `testHLSManifest` sont des symboles **internes partagés** — `MockHTTP` est référencé par 8 autres fichiers de tests du target mais défini uniquement ici. `MockReporter` n'est utilisé que par les 2 tests de reporting ; `resolveProgressive` (`private`) uniquement par les tests progressive.

**Découpe réalisée** :

| Fichier | Lignes | Contenu |
|---|---|---|
| `YouTubeResolverTests.swift` | 542 → **282** | imports + 12 tests (fallback clients, langue, erreurs HTTP, details, captions, live, métadonnées) |
| `YouTubeResolverTestSupport.swift` (nouveau) | **120** | `MockHTTP`, `MockReporter`, `json`, `client`, `videoID`, `testHLSManifest` (internes, même module) |
| `YouTubeResolverProgressiveTests.swift` (nouveau) | **73** | 4 tests progressive/résolution + `private func resolveProgressive` |
| `YouTubeResolverReportingTests.swift` (nouveau) | **89** | 2 tests de reporting |

**Vérifications statiques exécutées** :
- Intégrité : **471 lignes de contenu avant = 471 après, multiset identique** (hors imports et directives `#if`/#endif` dupliquées dans les en-têtes) ;
- Tests preserved : 12 + 4 + 2 = **18 `@Test`** (compte initial 18) ;
- Symboles déplacés définis **une seule fois** dans tout le target ; `MockHTTP` reste interne → les 8 fichiers consommateurs conservent leur visibilité ;
- Scope `private` : `resolveProgressive` uniquement dans `YouTubeResolverProgressiveTests.swift` ;
- En-têtes d'imports reproduits à l'identique (dont `#if canImport(FoundationNetworking)`) ;
- `git diff --check` OK.

**Note pré-existante (hors périmètre, inchangée)** : `YouTubeUpNextTests.swift` et `YouTubeInnerTubeLocaleClientTests.swift` déclarent leurs propres `json`/`client`. Situation antérieure à ce lot, non modifiée ; à revoir seulement si un conflit de noms interne apparaît un jour à la compilation (Phase 6).

## Reste à faire (increments suivants)

| Fichier | Lignes | Analyse requise avant découpe |
|---|---|---|
| `CatalogServiceLive.swift` | ~739 | **Production** : responsabilités, API publique, consommateurs ; découpage plus risqué (RS-05) |
| `XMLTVParser.swift` | ~659 | **Production** : parser XMLTV, frontières par entités |
| `YouTubeResolver.swift` | ~538 | **Production** : resolver, fortement couplé aux tests ci-dessus |
| `XtreamClient.swift` | ~516 | **Production** : client Xtream |

Recommandation : traiter ces 4 fichiers **un par un**, chacun avec sa propre revue statique d'intégrité, en commençant par celui dont les frontières sont les plus nettes après analyse. Ne pas découper si le bénéfice est faible (règle roadmap).

## Risques et validations différées

- **RS-05 (P1)** reste **ouvert** : les preuves ci-dessus sont lexicales ; seule la compilation Phase 6 (`swift test --package-path Packages/StremioKit` et `Packages/YouTubeKit`) confirmera l'absence de casse.
- **RP-08 (P3)** : 2 fichiers sur 6 traités statiquement.
- Tous les tests restent **`NOT_RUN`** ; aucun comportement modifié (déplacements purs de déclarations).
