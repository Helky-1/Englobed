# LOT 2.5 — Étude technique : tests du lecteur

**Date : 30 décembre 2026 — Étude statique uniquement, sans implémentation.**
**Statut : `IN_PROGRESS` (étude livrée) — arbitrage utilisateur requis avant toute modification. Tous les tests cités sont `NOT_RUN`.**

Document de préparation demandé avant d'ouvrir le LOT 2.5 : inventaire des politiques testables, analyse de `makeLoadOptions()`, analyse de `project.yml`, comparaison de deux approches de test. **Aucun fichier de production, aucun `project.yml`, aucune target n'ont été modifiés.**

---

## 1. Inventaire des politiques du lecteur testables indépendamment

Les politiques pures résident dans `Packages/EnglobeDCore/Sources/EnglobeDCore/` (import `Foundation` uniquement, types `Sendable`, fonctions statiques sans état) :

| Politique | Fichier | Test dédié existant |
|---|---|---|
| `LivePlaybackPolicy` | `LivePlaybackPolicy.swift` | ✅ `LivePlaybackPolicyTests.swift` |
| `LiveStartupPlan` | `LiveStartupPlan.swift` | ✅ `LiveStartupPlanTests.swift` |
| `LiveReconnectPolicy` | `LiveReconnectPolicy.swift` | ✅ `LiveReconnectPolicyTests.swift` |
| `LiveHLSFallbackPolicy` | `LiveHLSFallbackPolicy.swift` | ✅ `LiveHLSFallbackPolicyTests.swift` |
| `LiveStability` (+ `EngineBounds`) | `LiveStability.swift` | ✅ `LiveStabilityTests.swift` |
| `VODPlaybackPolicy` | `VODPlaybackPolicy.swift` | ✅ `VODPlaybackPolicyTests.swift` |
| `PlaybackStartup` | `PlaybackStartup.swift` | ✅ `PlaybackStartupTests.swift` |
| `PlaybackEndTime` | `PlaybackEndTime.swift` | ✅ `PlaybackEndTimeTests.swift` |
| `DisplayCriteriaPolicy` | `DisplayCriteriaPolicy.swift` | ✅ `DisplayCriteriaPolicyTests.swift` |
| `IPTVZapTurn` | `IPTVZapTurn.swift` | ✅ `IPTVZapTurnTests.swift` |
| `ZapProgress` | `ZapProgress.swift` | ✅ `ZapProgressTests.swift` |
| `LiveTVChannelUIWindow` | `LiveTVChannelUIWindow.swift` | ✅ `LiveTVChannelUIWindowTests.swift` |
| `SkipAccumulator`, `ChapterAtPosition`, `InteractionGate`, `PerformanceProfile`, `ProgrammeProgress`, `SeasonProgress`, `PlayButtonInfo`, `ConstantTime`, `ContrastRatio`… | fichiers dédiés | ✅ tests dédiés présents (inventaire LOT 0.1, 45 fichiers EnglobeDCore) |
| `LiveTVViewportPrefetch` | `LiveTVViewportPrefetch.swift` (enum `Sendable`, `import Foundation`, `pageBounds(around:endIndex:ahead:behind:totalCount:)`) | ✅ **tests existants** : `@Suite("LiveTVViewportPrefetch")` dans `LiveTVChannelUIWindowTests.swift:144` (4 cas) — le grep initial par nom de fichier l'avait manqué, **voir correctif §7** ; lacune résiduelle : cas limites (comblée §7) |
| `VODPlaybackOptions` / `VODPlaybackPreferences` | `VODPlaybackOptions.swift`, `VODPlaybackPreferences.swift` | ✅ structs de données `Equatable` sans logique, instanciées et assertées dans `VODPlaybackPolicyTests.swift` — **pas de test dédié nécessaire** (justification §7) |
| `LivePlaybackPhase` | `LivePlaybackPhase.swift` | ✅ enum sans logique ; les 9 cas exercés indirectement via `LivePlaybackPolicyTests.swift` (`isWaiting`) — **pas de test dédié nécessaire** (justification §7) |

**Note (RP-24)** : l'étude initiale annonçait une absence de tests pour `LiveTVViewportPrefetch` — **cette conclusion était erronée** et est corrigée en §7. La lacune réelle est une couverture partielle des cas limites.

## 2. Analyse de `makeLoadOptions()` et de ses dépendances

- **Localisation** : `TV/Sources/PlayerView+Load.swift:14` (extension de `PlayerModel`) ; `applyVODOptions` dans `TV/Sources/PlayerView+VOD.swift:6` ; **9 sites d'appel** recensés au LOT 0.1.
- **Classe porteuse** : `final class PlayerModel` (`TV/Sources/PlayerView.swift:23`), `@Observable @MainActor`.
- **Imports du fichier porteur** : `AetherEngineFeatures`, `AVKit`, `Combine`, `Observation`, `EnglobeDCore`, `StremioKit`, `SwiftUI`, `TwitchKit`, `UIKit`, `YouTubeKit`, `YouTubeMusicKit`.
- **Conséquence** : `makeLoadOptions()` lit l'état applicatif (`PlayerModel`, ~20 dépendances d'état recensées au LOT 0.1), accède à des éléments `UIKit` (fenêtre) et construit des `LoadOptions` AetherEngine. **Ce n'est pas une fonction pure** : la tester unitairement exige soit un host d'application (target de tests avec `TEST_HOST`), soit une refactorisation de production par injection de dépendances — ce qui sort du périmètre « sans modifier l'architecture de production ».
- **RP-09 confirmée** : aucun test de `makeLoadOptions()` n'existe ; les 6 suites de tests SPM ne compilent pas la cible applicative `EnglobeD`.

## 3. Analyse de la configuration XcodeGen (`project.yml`)

- Projet généré par **XcodeGen** ; plateforme **tvOS 26.6**, `SWIFT_VERSION 5.0`, packages tools 6.1.
- **2 targets seulement** :
  - `EnglobeD` (`type: application`, ligne 35, sources en dossier `TV/Sources`) ;
  - `EnglobeDTopShelf` (`type: tv-app-extension`, ligne 115).
- **Aucune target de tests** dans le projet Xcode. Les 141 fichiers de tests vivent exclusivement dans les packages SPM (`Packages/*/Tests`) et s'exécutent via `swift test --package-path Packages/<Kit>`.
- Une target de tests applicatif nécessiterait : ajout d'une target `bundle.unit.test` dans `project.yml` (sources `TV/Tests` à créer), réglages `TEST_HOST`/`BUNDLE_LOADER` pointant sur `EnglobeD`, `@testable import EnglobeD`, et vérification de la prise en compte dans le scheme au `xcodegen generate`. **Aucun de ces points n'est vérifiable sans XcodeGen/macOS** — ils sont donc hypothétiques à ce stade.

## 4. Comparaison des deux approches

### Approche 1 — Tester uniquement les politiques pures + documenter les lacunes

| Dimension | Détail |
|---|---|
| **Contenu** | Ajouter les tests manquants des politiques pures dans `Packages/EnglobeDCore/Tests/EnglobeDCoreTests/` (au minimum `LiveTVViewportPrefetchTests.swift` ; confirmer/compléter `VODPlaybackOptions`, `VODPlaybackPreferences`, `LivePlaybackPhase`). Documenter précisément ce qui reste non couvert (`makeLoadOptions()`, transitions `PlayerModel`, erreurs de chargement réelles). |
| **Fichiers concernés** | Uniquement des **nouveaux fichiers de tests SPM** + documentation. Zéro modification de production, zéro modification de `project.yml`. |
| **Avantages** | Exécutables avec les commandes déjà en place (`swift test --package-path Packages/EnglobeDCore`) et **déjà câblées dans la CI existante** (GitHub Actions et Bitrise lancent les 6 suites ; Codemagic 4/6) ; réversible ; conforme à la contrainte « sans modifier l'architecture de production » ; certaines suites tournent déjà hors macOS (precedent consigné : tests IPTVKit exécutés sous Swift 6.1 Linux). |
| **Risques** | RP-09 reste ouverte (`makeLoadOptions()` non couverte) ; sentiment de couverture si les lacunes ne sont pas documentées ; les tests écrits ici restent `NOT_RUN` jusqu'à exécution réelle. |
| **Conséquences Phase 6** | Compilation de l'app + exécution des 6 suites existantes ; le comportement lecteur reste validé par la recette Apple TV ; **aucun changement CI requis**. |

### Approche 2 — Target de tests dédiée couvrant aussi `makeLoadOptions()`

| Dimension | Détail |
|---|---|
| **Contenu** | Nouvelle target `bundle.unit.test` XcodeGen avec `TEST_HOST` sur `EnglobeD`, tests `@testable import EnglobeD` de `makeLoadOptions()` et des transitions de `PlayerModel`. |
| **Fichiers concernés** | `project.yml` (modifié), nouveau dossier `TV/Tests/`, et **très probablement une refactorisation de production** de `PlayerModel`/`makeLoadOptions()` pour rendre l'initialisation testable (injection des dépendances UIKit/AetherEngine/état) — car la classe est `@MainActor @Observable` et couplée à `UIKit`, `AVKit`, `AetherEngineFeatures`. |
| **Avantages** | Couvre RP-09 (configuration lecteur réellement testée) ; filet de sécurité avant les refactorings du LOT 2.2. |
| **Risques** | Modification de la configuration de build non vérifiable ici ; refactorisation de production à risque de régression **avant même la première compilation de référence** (Phase 6) ; host de tests sur simulateur tvOS ; resolution du package distant AetherEngine en contexte de test ; **aucun workflow CI n'exécute `xcodebuild test` aujourd'hui et l'accès CI est `BLOCKED` (LOT 0.3)** → ces tests ne tourneraient que localement sur Mac, sans effet de gate. |
| **Conséquences Phase 6** | `xcodegen generate` doit produire une target valide ; plan de tests Mac à créer ; mise à jour CI indispensable pour en faire des gates — **bloquée tant que LOT 0.3 l'est** ; périmètre de stabilisation fortement augmenté. |

## 5. Recommandation

**Approche 1 maintenant**, pour trois raisons factuelles :
1. Elle est exécutable avec l'outillage et la CI **existants**, sans toucher à la production ni à `project.yml`.
2. L'approche 2 conditionne sa valeur à deux choses indisponibles aujourd'hui : un accès CI (LOT 0.3 `BLOCKED`) pour que les tests fassent office de gate, et une refactorisation d'injection de `PlayerModel` qu'il est prudent de ne pas faire **avant** d'avoir une compilation de référence en Phase 6.
3. Les lacunes pures identifiées (RP-24) sont comblables immédiatement et à faible risque.

**Approche 2 à réévaluer** après la Phase 6 (compilation de référence obtenue) et le rétablissement de l'accès CI, avec un arbitrage dédié portant sur la refactorisation d'injection de `PlayerModel`.

## 6. Arbitrage demandé à l'utilisateur

**Décision utilisateur (30 décembre 2026) : APPROCHE 1 VALIDÉE.** Le LOT 2.5 est ouvert sur la branche `vibe/lot-2-5-tests-lecteur-82a11d` : rédaction des tests des politiques pures manquantes (RP-24) + documentation des lacunes `makeLoadOptions()` (RP-09 maintenue ouverte). L'approche 2 sera réévaluée après la Phase 6 et le rétablissement de l'accès CI. Implémentation ci-après, tests `NOT_RUN`.

- **Option 1 (recommandée)** : LOT 2.5 = rédaction des tests de politiques pures manquantes (RP-24) + documentation des lacunes `makeLoadOptions()` (RP-09 maintenue ouverte). Exécution reportée Phase 6.
- **Option 2** : LOT 2.5 = target de tests applicatif dédiée (modification `project.yml` + probable refactorisation `PlayerModel`), en acceptant les risques listés §4 et le fait que ces tests ne seront pas câblés en CI tant que LOT 0.3 est bloqué.
- **Option 3** : reporter entièrement le LOT 2.5 après la Phase 6.

**Dans tous les cas : aucun test ne sera exécuté dans cet environnement ; tout reste `NOT_RUN` jusqu'à la Phase 6.**

---

## 7. Implémentation et correctif (30 décembre 2026)

**Correctif sur l'étude initiale** : la vérification par nom de fichier (`ls | grep -i viewport`) avait conclu à tort que `LiveTVViewportPrefetch` n'avait aucun test. La recherche par **symbole** dans les tests a révélé une suite existante `@Suite("LiveTVViewportPrefetch")` dans `LiveTVChannelUIWindowTests.swift:144` (4 cas : nominal, clamp début/fin, total vide, `endIndex` postérieur). RP-24 est corrigée en conséquence : il ne s'agit pas d'une absence de tests mais d'une **couverture partielle des cas limites**.

**Travail réalisé (approche 1 validée)** — ajout de 4 tests de cas limites dans la suite existante `LiveTVViewportPrefetchTests` (`Packages/EnglobeDCore/Tests/EnglobeDCoreTests/LiveTVChannelUIWindowTests.swift`), valeurs attendues recalculées manuellement depuis le code de `pageBounds` :

| Test ajouté | Branche de code couverte | Valeur attendue |
|---|---|---|
| `pageBoundsBeyondCatalogue` | `guard lo < hi else { return nil }` (index 150, total 100) | `nil` |
| `pageBoundsNegativeParameters` | `max(0, ahead)` / `max(0, behind)` | `behind: -3` → `(offset 10, limit 5)` ; `ahead: -5` → `(offset 6, limit 4)` |
| `pageBoundsEndIndexBeforeIndex` | `max(endIndex ?? index, index)` avec `endIndex: 5 < index: 10` | `(offset 8, limit 7)` |
| `pageBoundsNegativeTotalCount` | `guard totalCount > 0` avec `totalCount: -5` | `nil` |

**Non retenu (justifié)** :
- `VODPlaybackOptions` / `VODPlaybackPreferences` : structs de données `Equatable` sans logique, déjà instanciées et assertées dans `VODPlaybackPolicyTests.swift` (ex. `#expect(resolved == VODPlaybackOptions())`) ; un test dédié ne vérifierait que de l'affectation de propriétés.
- `LivePlaybackPhase` : enum sans logique ; ses 9 cas sont exercés indirectement par `LivePlaybackPolicyTests.swift` (`isWaiting(phase:hasFirstFrame:)`).

**Fichiers modifiés** : un seul fichier de test (`LiveTVChannelUIWindowTests.swift`, +58 lignes, **aucun test existant modifié ni supprimé**). Aucune modification de production, de `project.yml` ou de workflow CI.

**Vérifications** : revue statique croisée code/tests, valeurs attendues recalculées manuellement, `git diff --check`. **Tests NON exécutés (`NOT_RUN`)** — pas de toolchain Swift dans cet environnement ; exécution reportée Phase 6 : `swift test --package-path Packages/EnglobeDCore`.
