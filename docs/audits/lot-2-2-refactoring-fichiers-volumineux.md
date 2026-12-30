# LOT 2.2 — Refactoring des fichiers volumineux

**Date : 30 décembre 2026 — Branche `vibe/lot-2-2-refactoring-82a11d` (base `806e649`).**
**Statut : `IMPLEMENTED` (statique) + `STATICALLY_REVIEWED` + `NOT_RUN` — les 6 fichiers de la liste sont traités (5 découpes + 1 statu quo documenté, option B validée) ; increments 1–2 commités `150ffc2`, 3 commité `82cc63b`, 4 commité `8035f8b`, 5–6 et présente mise à jour non commités. Aucun test exécuté.**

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

## Increment 3 — `CatalogServiceLive.swift` découpé en 3 fichiers ✅ statique

**Fichier** : `Packages/StremioKit/Sources/StremioKit/CatalogServiceLive.swift` (739 lignes, **production**). Analyse livrée puis **option A validée par l'utilisateur le 30/12/2026** ; implémentation réalisée statiquement (non commitée).

**Structure constatée** : 3 types top-level, sans `extension` ni `// MARK` :

| Type | Lignes | Visibilité | Dépendances | Consommateurs externes |
|---|---|---|---|---|
| `CatalogPageCache` | 8–104 (~97) | interne | aucune vers les 2 autres | `LiveCatalogService` (3 refs) + `HomeCatalogTestSupport.swift` (tests) |
| `LiveCatalogService` | 106–596 (~491) | `public struct` | `CatalogPageCache` uniquement | tests StremioKit + app |
| `LiveMetaService` | 598–739 (~142) | `public final class` | aucune | `TV/Sources/StremioServicesHost.swift` (cible app) |

**Conditions de découpe vérifiées (toutes vertes)** :
- **Aucun `fileprivate`** dans le fichier → aucun accès « même fichier uniquement » à casser ;
- **Aucune extension** de ces types (dans le fichier ou ailleurs dans `Packages`/`TV`) → pas d'accès `private` d'extension inter-fichiers ;
- Graphe de dépendances acyclique et orienté : `LiveCatalogService` → `CatalogPageCache` ; `LiveMetaService` indépendante ;
- Niveaux d'accès à préserver identiques après déplacement (même module StremioKit) : `public` pour les deux services (consommateur app), interne pour le cache (consommateur tests) ;
- En-tête d'imports répliquable à l'identique (`Foundation` + `#if canImport(FoundationNetworking)`).

**Proposition (option A, recommandée)** — déplacements purs, même méthode de preuve que les increments 1–2 :
- `CatalogPageCache.swift` (~105 lignes) : en-tête + `CatalogPageCache` ;
- `LiveCatalogService.swift` (~491 lignes) : en-tête + `LiveCatalogService` ;
- `LiveMetaService.swift` (~142 lignes) : en-tête + `LiveMetaService` ;
- suppression de `CatalogServiceLive.swift` (git détectera les renommages).

**Options écartées** : B (extraire seulement `LiveMetaService`, laisserait ~597 lignes) ; C (ne rien faire — bénéfice réel de revue/navigation pour 3 types cohérents, cas typique des « frontières naturelles » de la roadmap).

**Risques** : code de production (RS-05, P1) ; mitigations = API publique inchangée, aucun consommateur à modifier, preuves statiques exhaustives (multiset de lignes, unicité, scopes) ; confirmation finale = compilation Phase 6. `LiveCatalogService.swift` résulterait à ~491 lignes, juste sous le seuil des 500 — acceptable, à surveiller.

**Implémentation réalisée (option A validée)** et **vérifications statiques exécutées** :
- 3 fichiers écrits par déplacements purs, ancien fichier supprimé : `CatalogPageCache.swift` (104 lignes), `LiveCatalogService.swift` (496), `LiveMetaService.swift` (147) ;
- Intégrité : **687 lignes de contenu avant = 687 après, multiset identique** (hors imports et directives de compilation dupliquées dans les en-têtes) ;
- Chacun des 3 types défini **exactement une fois** dans `Sources/StremioKit` ; aucun `fileprivate` introduit ;
- Consommateurs **non modifiés** : `TV/Sources/StremioServicesHost.swift` (2 refs `LiveMetaService`) et `HomeCatalogTestSupport.swift` (3 refs `CatalogPageCache`) — visibilité de module préservée ;
- Cible `StremioKit` sans restriction `sources:` → nouveaux fichiers inclus automatiquement ;
- `git diff --check` OK. **Compilation et tests `NOT_RUN`** (Phase 6).

## Increment 4 — `XMLTVParser.swift` découpé en 2 fichiers ✅ statique

**Fichier** : `Packages/IPTVKit/Sources/IPTVKit/XMLTVParser.swift` (659 lignes, **production**). **Option A validée par l'utilisateur le 30/12/2026** ; implémentation réalisée statiquement (non commitée). Cas plus délicat que l'increment 3 : des déclarations `private` top-level étaient partagées dans le fichier.

**Structure constatée** :

| Déclaration | Lignes | Visibilité | Utilisée par |
|---|---|---|---|
| `XMLTVParseOptions` | 4–30 | `public` | parser + `IPTVCatalog+XMLTV.swift` + tests |
| `XMLTVIndexedParse` / `XMLTVEPGMatchKind` | 31–46 | internes | parser uniquement |
| `XMLTVParser` | 47–253 | `public enum` | `IPTVCatalog+XMLTV.swift`, tests |
| `XMLTVDelegate` | 254–508 | **`private` top-level** | **`XMLTVParser` (lignes 49, 77)** + membres lus : `entries`, `filteredIndex`, `sawError` (`private(set)`), `builtDirectory` |
| `XMLTVDate` | 509–650 | interne | delegate (320–321) + `ParserAndURLTests.swift` (@testable) |
| `extension String.strippingDuplicateSuffix` | 651–659 | **`private`** | **parser uniquement (lignes 123, 130)** |

**Contraindre identifié** : une découpe entre le parser (47–253) et le delegate (254–508) casse deux scopes `private` de fichier — la classe `XMLTVDelegate` (instanciée par le parser) et l'extension `String` (appelée par le parser). Aucun `fileprivate` dans le fichier ; les getters `private(set)` du delegate sont internes en lecture (les setters restent dans la classe) ; cible IPTVKit sans restriction `sources:`.

**Option A (recommandée) — 2 fichiers, UN changement de visibilité explicite** :
- `XMLTVParser.swift` conservé : lignes 1–253 **+** le bloc `private extension String` déplacé depuis 651–659 (utilisé uniquement côté parser) → ~262 lignes, **aucun changement de visibilité de ce côté** ;
- `XMLTVDelegate.swift` (nouveau) : lignes 254–650 (`XMLTVDelegate` + `XMLTVDate`) → ~397 lignes, avec **un seul changement** : `private final class XMLTVDelegate` → `final class XMLTVDelegate` (interne au module). Les lectures du parser restent valides (getters internes), `XMLTVDate` reste interne (tests @testable préservés), API publique inchangée, comportement identique ;
- Preuves statiques applicables : multiset de lignes identique **à l'exception assumée de la ligne de déclaration du delegate** (mot-clé `private` retiré), unicité des symboles, scopes vérifiés.

**Option B — ne pas découper** : le couplage private parser↔delegate est peut-être intentionnel (delegate = détail d'implémentation SAX) ; la règle roadmap « ne pas découper si le bénéfice est faible » s'appliquerait ; risque zéro mais le fichier reste à 659 lignes.

**Option C — extraction minimale** : sortir uniquement `XMLTVParseOptions`/`XMLTVIndexedParse`/`XMLTVEPGMatchKind` (4–46), déplacement pur mais 659→~616 lignes, bénéfice faible — non recommandée.

**Arbitrage demandé** : A (bénéfice réel, une visibilité interne élargie non vérifiable par compilation avant Phase 6) ou B (statu quo documenté) ?

**Implémentation réalisée (option A validée)** et **vérifications statiques exécutées** :
- `XMLTVParser.swift` conservé : **262 lignes** (lignes 1–253 + `private extension String` déplacée, **restée `private`**, appelée uniquement lignes 123/130) ;
- `XMLTVDelegate.swift` (nouveau) : **398 lignes** (`XMLTVDelegate` + `XMLTVDate`), avec **UN seul changement** : `private final class XMLTVDelegate` → `final class XMLTVDelegate` (interne au module) ;
- Intégrité : **615 lignes de contenu avant = 615 après**, et le comparateur exhausted ne relève **que les 2 variantes de la ligne de déclaration du delegate** (preuve « CONFORME — unique changement = visibilité XMLTVDelegate") ; aucun autre changement de contenu ;
- Symboles définis une fois chacun : `XMLTVParseOptions`/`XMLTVParser`/`extension String` côté parser, `XMLTVDelegate`/`XMLTVDate` côté delegate ; `strippingDuplicateSuffix` défini et appelé uniquement dans le fichier parser ;
- `XMLTVDelegate` interne instancié par le parser (lignes 49/77) : accès inter-fichiers de même module valide ; getters `private(set)` internes en lecture, setters inchangés dans la classe ;
- Consommateurs non modifiés : `IPTVCatalog+XMLTV.swift`, `ParserAndURLTests.swift` (`XMLTVDate` reste interne, @testable préservé) ; cible IPTVKit sans restriction `sources:` ;
- `git diff --check` OK. **Compilation et tests `NOT_RUN`** (Phase 6).

## Increment 5 — Analyse de `YouTubeResolver.swift` (recommandation : ne pas découper le cœur)

**Fichier** : `Packages/YouTubeKit/Sources/YouTubeKit/YouTubeResolver.swift` (538 lignes, **production**). **Décision utilisateur (30/12/2026) : option B validée — statu quo documenté, aucune modification de code.** Le couplage `private` est acté comme justifié ; une réduction de `stream` (~215 lignes) relèverait d'une refactorisation algorithmique à arbitrer séparément avec tests en Phase 6.

**Structure constatée** : un **type unique** — `public protocol YouTubeResolving` (6–9) + son `public extension` (11–16, autonome) + `public struct YouTubeResolver` (17–538, ~522 lignes). Aucun `fileprivate`, aucun autre type top-level.

**Membres de la struct** : 4 propriétés stockées `private` (`http`, `clients`, `manifestDirectory`, `localeProvider`), 2 internes (`reporter`, `resolutionID`), `public init`, `public resolve` (49–137), `public details` (138–159), et **5 méthodes `private` inter-appelées** (`playerAnswer`, `playableJSON`, `stream` ~215 lignes, `fetchManifest`, `player`) — **9 membres privés au total**.

**Pourquoi la découpe du cœur est déconseillée** :
1. Seuil des 500 lignes dépassé de **7,6 % seulement** (538) — bénéfice marginal ;
2. Couplage `private` dense : `private` n'est accessible que dans le fichier de déclaration (et ses extensions du même fichier) ; toute découpe par extensions exigerait d'élargir **~9 déclarations** private→interne (contre **1** pour XMLTVParser) — risque nettement supérieur sans compilation (RS-05) ;
3. Le pattern d'extension séparée **existe déjà** pour ce type : `YouTubeResolver+Diagnostics.swift` (153 lignes, types `YouTubePlayerAnswer`/`YouTubePlayerHTTPResponse` + extension n'utilisant que des membres internes) — c'est le choix d'architecture du projet ; découper le cœur irait à son encontre ;
4. La complexité réelle est concentrée dans `stream` (~215 lignes, privée) : la réduire relèverait d'une **refactorisation algorithmique fonctionnelle**, pas d'un déplacement de déclarations — hors périmètre « découpage de fichiers », à arbitrer séparément avec tests (NOT_RUN).

**Options** :
- **B (recommandée)** : ne pas découper le cœur ; documenter le couplage private comme justifié (règle roadmap « ne pas découper si le bénéfice est faible ») ;
- **C (micro-extraction optionnelle)** : sortir `YouTubeResolving` + son extension (6–16) dans `YouTubeResolving.swift` — déplacement pur quasi sans risque (protocole public autonome) mais 538→~522 lignes, ne résout pas le dépassement de seuil ; convention « un protocole par fichier » seulement ;
- **A (déconseillée)** : découpe par extensions avec élargissement de ~9 visibilités private→interne.

## Increment 6 — `XtreamClient.swift` découpé en 2 fichiers ✅ statique

**Fichier** : `Packages/IPTVKit/Sources/IPTVKit/XtreamClient.swift` (516 lignes, **production**). **Option A validée par l'utilisateur le 30/12/2026** ; implémentation réalisée statiquement (non commitée).

**Structure constatée** : `public actor XtreamClient` (4–405, ~402 lignes) + `// MARK: - DTOs` (406) + 6 DTOs (408–509 : `XtreamAuthPayload` **public**, `XtreamCategoryDTO`, `XtreamLiveDTO`, `FlexString`, `FlexInt`, `XtreamEPGDTO` internes) + `private func parseXtreamDate` (510–516). Aucun `fileprivate`.

**Vérifications de faisabilité (toutes vertes)** :
- `parseXtreamDate` (privée top-level) n'est appelée **que dans le bloc DTOs** (lignes 501 et 506, dans `XtreamEPGDTO`) → elle **se déplace avec les DTOs en restant `private`** ;
- les DTOs utilisés par l'acteur (`XtreamAuthPayload`, `XtreamCategoryDTO`, `XtreamLiveDTO`, `XtreamEPGDTO`) sont publics ou **internes** → accès inter-fichiers de même module préservé ;
- seul consommateur externe des DTOs : `ParserAndURLTests.swift` utilise `XtreamAuthPayload.ServerInfo` (**public**) → préservé ;
- cible IPTVKit sans restriction `sources:` ; membres privés de l'acteur (`session`, `rateLimiter`, `breaker`) inchangés dans leur fichier.

**Option A (recommandée) — déplacements purs, AUCUN changement de visibilité** :
- `XtreamClient.swift` conservé : lignes 1–405 (imports + acteur) → ~405 lignes ;
- `XtreamDTOs.swift` (nouveau) : lignes 406–516 (MARK + 6 DTOs + `parseXtreamDate` privée) avec en-tête `import Foundation` → ~111 lignes ;
- preuves applicables : multiset de lignes strictement identique, unicité des symboles, scope `private` de `parseXtreamDate` préservé (définition + 2 appels dans le même fichier), API publique inchangée.

**Option B** : ne pas découper (516 lignes, seuil dépassé de 3 % seulement ; bénéfice réel mais modeste — séparation DTOs/acteur). Les deux options sont défendables ; A est à risque très faible car sans aucun changement de visibilité.

**Implémentation réalisée (option A validée)** et **vérifications statiques exécutées** :
- `XtreamClient.swift` conservé : **404 lignes** (imports + `public actor XtreamClient` intact) ;
- `XtreamDTOs.swift` (nouveau) : **113 lignes** (`import Foundation` + MARK + 6 DTOs + `private func parseXtreamDate`) ;
- Intégrité : **475 lignes de contenu avant = 475 après, STRICTEMENT IDENTIQUES** (aucun changement de visibilité, contrairement à l'increment 4) ;
- 8 symboles définis une fois chacun dans les fichiers attendus ; `parseXtreamDate` : définition + 2 appels (lignes 98/103) **uniquement dans `XtreamDTOs.swift`** — scope `private` préservé ;
- Consommateurs non modifiés : acteur (DTOs internes, même module), `ParserAndURLTests.swift` (`XtreamAuthPayload.ServerInfo` public) ; cible IPTVKit sans restriction `sources:` ;
- `git diff --check` OK. **Compilation et tests `NOT_RUN`** (Phase 6).

## Bilan final du LOT 2.2 (30 décembre 2026)

**Les 6 fichiers de la liste roadmap sont traités statiquement : 5 découpes + 1 statu quo documenté.**

| Fichier | Décision | Résultat | Preuve |
|---|---|---|---|
| `StremioKitTests.swift` (737) | Découpé (inc. 1, commité `150ffc2`) | 395 + `HomeCatalogTestSupport.swift` 181 + `HomeRowsStreamTests.swift` 171 | 657 lignes identiques, 24 `@Test` |
| `YouTubeResolverTests.swift` (542) | Découpé (inc. 2, commité `150ffc2`) | 282 + 3 fichiers (support 120, progressive 73, reporting 89) | 471 lignes identiques, 18 `@Test` |
| `CatalogServiceLive.swift` (739) | Découpé (inc. 3, commité `82cc63b`) | `CatalogPageCache.swift` 104 + `LiveCatalogService.swift` 496 + `LiveMetaService.swift` 147 | 687 lignes identiques |
| `XMLTVParser.swift` (659) | Découpé (inc. 4, commité `8035f8b`) | `XMLTVParser.swift` 262 + `XMLTVDelegate.swift` 398 ; **1 changement de visibilité assumé** (`XMLTVDelegate` private→interne, option A validée) | comparateur : seules les 2 variantes de la déclaration diffèrent |
| `YouTubeResolver.swift` (538) | **Statu quo documenté** (inc. 5, **option B validée**) | aucun changement ; couplage private justifié (9 membres), pattern `+Diagnostics` existant | analyse documentée |
| `XtreamClient.swift` (516) | Découpé (inc. 6, non commité) | `XtreamClient.swift` 404 + `XtreamDTOs.swift` 113, **zéro changement de visibilité** | 475 lignes strictement identiques |

**État des validations** : toutes les découpes sont des déplacements de déclarations (sauf la visibilité assumée de l'increment 4) ; **aucune compilation ni aucun test exécuté — tout reste `NOT_RUN`** ; RS-05 (P1) reste ouvert jusqu'à la compilation Phase 6 (`swift test --package-path Packages/StremioKit`, `Packages/YouTubeKit`, `Packages/IPTVKit`) ; RP-08 à clore sur preuve Phase 6. Point résiduel hors liste : `ContentState.swift` (RP-22/C6) documenté pour un traitement ultérieur.

**Prochain lot recommandé** : LOT 2.3 (États UI), en respectant les décisions de conservation A11/A12/A13, la restriction Twitch et sans rouvrir les convergences déjà documentées ; puis LOT 2.4 (décision `Package.resolved` requise) et Phase 4.

| Fichier | Lignes | Analyse requise avant découpe |
|---|---|---|
| ~~`CatalogServiceLive.swift`~~ | 739 → 3 fichiers | ✅ **Traité statiquement (increment 3)** : `CatalogPageCache.swift` 104, `LiveCatalogService.swift` 496, `LiveMetaService.swift` 147 ; intégrité prouvée (687 lignes identiques) |
| ~~`XMLTVParser.swift`~~ | 659 → 2 fichiers | ✅ **Traité statiquement (increment 4)** : `XMLTVParser.swift` 262 + `XMLTVDelegate.swift` 398 ; unique changement = visibilité `XMLTVDelegate` (private→interne), prouvé par comparateur |
| `YouTubeResolver.swift` | 538 | ✅ **Arbitré « ne pas découper » (option B validée 30/12/2026)** : couplage private documenté comme justifié ; refactorisation algorithmique de `stream` éventuelle, à arbitrer séparément en Phase 6 |
| ~~`XtreamClient.swift`~~ | 516 → 2 fichiers | ✅ **Traité statiquement (increment 6, option A validée)** : `XtreamClient.swift` 404 + `XtreamDTOs.swift` 113 ; zéro changement de visibilité ; intégrité stricte (475 lignes identiques) |

Recommandation : traiter ces 4 fichiers **un par un**, chacun avec sa propre revue statique d'intégrité, en commençant par celui dont les frontières sont les plus nettes après analyse. Ne pas découper si le bénéfice est faible (règle roadmap).

## Risques et validations différées

- **RS-05 (P1)** reste **ouvert** : les preuves ci-dessus sont lexicales ; seule la compilation Phase 6 (`swift test --package-path Packages/StremioKit` et `Packages/YouTubeKit`) confirmera l'absence de casse.
- **RP-08 (P3)** : 2 fichiers sur 6 traités statiquement.
- Tous les tests restent **`NOT_RUN`** ; aucun comportement modifié (déplacements purs de déclarations).
