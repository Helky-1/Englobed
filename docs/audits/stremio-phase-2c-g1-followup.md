# EnglobeD — Phase 2C / correctif G1 — succès partiels Search et Versions

- **Date :** 29 décembre 2026
- **Base :** `main` à `843d4b8ebb7765430ebc4c8374bd36c641844475`, identique à `origin/main`, arbre de travail initial propre.
- **Prérequis vérifiés :** lot 2B présent dans `fa3a6ab`, lots 2C-1/2C-2/2C-3 présents dans `b55994b`, `f0e0451` et `843d4b8`.
- **Méthode :** analyse et correction statiques uniquement. **Aucune compilation, aucun `xcodebuild`, `swift build`, `swift test` ou `swiftc`, aucun script de compilation, aucun test automatisé, aucune CI et aucune recette Apple TV n’ont été exécutés.** L’utilisateur gère les builds et les tests.
- **Git :** travail direct sur `main` ; aucune branche créée, aucun commit, aucun push, aucun merge et aucune modification locale préexistante écrasée.
- **Documents parents :** [lot 2B](stremio-phase-2c-lot-2b.md), [contrats G1 / lot 2C-2](stremio-phase-2c-lot-errors.md), [lot 2C-3](stremio-phase-2c-lot-cleanup.md) et [validation](../validation.md).

## 1. Périmètre

Correctif ciblé des deux défauts résiduels G1 :

1. `TV/Sources/Versions.swift` et `TV/Sources/VersionsView+UI.swift` : distinction entre échec total, succès partiel et succès vide.
2. `TV/Sources/SearchView.swift` et `TV/Sources/SearchView+Results.swift` : signalement des échecs partiels Stremio avec ou sans résultats.

Sont également documentés dans ce rapport : `docs/audits/stremio-phase-2c-g1-followup.md` et `docs/validation.md`.

Hors périmètre et inchangés : contrats StremioKit, recherches et contrats Twitch/IPTV, autres univers, PlayFlow, lecteur, Design System partagé, catalogues de localisation, builds et tests.

## 2. Contrats G1 relus et signification des compteurs

### 2.1 Recherche — `CatalogSearchOutcome`

- `queriedCount` compte les **couplages addon/catalogue interrogés**, pas les addons uniques.
- `succeededCount` compte les couplages ayant répondu valablement, **y compris avec une liste vide**.
- `metas` contient les résultats fusionnés et dédoublonnés des réponses réussies.
- `hasNoSource` signifie `queriedCount == 0` : aucun catalogue applicable, pas une panne réseau.
- `isTotalFailure` signifie `queriedCount > 0 && succeededCount == 0`.
- `displayableFailures` exclut les annulations. Le correctif utilise ce tableau avec `succeededCount`, plutôt que `isPartial` seul, afin de ne jamais afficher une annulation.

### 2.2 Versions — `StreamEvent`

- `.option` prouve qu’un addon a répondu avec au moins une version ; le chargement progressif est conservé.
- `.addonEmpty` prouve qu’un addon a répondu valablement sans version.
- `.addonFailed` porte un `AddonFailure` ; les annulations sont ignorées par l’UI.
- `.finished` termine le flux global ; ce n’est pas un compteur d’addons terminés. Une annulation termine le flux sans `.finished`.

Le flux n’expose pas de `queriedCount`. `VersionsView` applique donc le même prédicat que `LiveStreamService` — `manifest.supports(resource: "stream", type:id:)` — pour déterminer les addons applicables avant de lancer le flux avec cette liste.

Les grandeurs restent distinctes :

- `successfulAddonIDs.count` : addons ayant répondu valablement, avec options ou liste vide ;
- `built.count` / `rows.count` : lignes dédoublonnées construites, pas le nombre brut de versions reçues ;
- `playable.count` : versions réellement ouvrables sur tvOS selon `isPlayableOnTV`, utilisé pour l’auto-ouverture, pas pour déterminer le succès réseau.

## 3. Défaut A — Versions

### 3.1 Condition défectueuse

La condition initiale était :

```swift
if built.isEmpty || succeededCount == 0 {
    error = L("Couldn't load versions. Check your addons and try again.")
}
```

Un addon pouvait répondre valablement avec `[]` pendant qu’un autre échouait. `built.isEmpty` était alors vrai malgré un succès, et la situation était présentée comme un échec total. Le message partiel utilisait en outre le même `error` que l’échec bloquant, ce qui sélectionnait un état d’erreur plein lorsque aucune ligne n’était disponible.

### 3.2 Conditions corrigées

- Les addons applicables sont filtrés explicitement. Aucun addon installé ou aucun addon compatible produit `noSourceMessage`, sans erreur réseau.
- `.option` et `.addonEmpty` insèrent l’identifiant de l’addon dans `successfulAddonIDs`. Les options dupliquées ne gonflent pas le nombre de succès.
- Échec total : `!loadFailures.isEmpty && succeededCount == 0`.
- Succès partiel : `!loadFailures.isEmpty && succeededCount > 0`, avec message partiel séparé et suppression du bandeau si l’auto-ouverture va lancer la lecture.
- L’auto-ouverture exige désormais au moins une réponse réussie ; elle conserve ses autres conditions et ses générations.
- `built.isEmpty` n’intervient plus dans la détermination de l’échec total.

### 3.3 Présentation finale

| Situation | État final statique |
|---|---|
| Tous les addons réussissent avec des versions | Lignes progressives, tri et filtres conservés ; aucun avertissement. |
| Tous réussissent sans version | `EnglobedMessageStateView(kind: .empty)` normal avec « Search again ». |
| Certains réussissent avec versions, d’autres échouent | Versions conservées ; message discret dans l’en-tête. L’erreur d’ouverture éventuelle reste prioritaire pour éviter deux messages. |
| Certains réussissent sans version, d’autres échouent | État `.empty`, message vide existant suivi de « Some addons couldn't be reached. », avec « Search again » ; pas d’état d’erreur total. |
| Tous échouent | `error` bloquant, état `.error` avec « Try again » lorsque aucune ligne n’est disponible. |
| Aucun addon applicable | Message dédié dans un état `.empty`, distinct du vide normal et de l’erreur réseau. |
| Annulation / génération obsolète | Retour silencieux grâce à `isCurrentLoad` ; aucun message parasite. |

## 4. Défaut B — Search

### 4.1 Défaut initial

`searchError` n’était posé que si la liste fusionnée était vide et si `stremioOutcome.isTotalFailure` était vrai. Un succès partiel sans résultat était donc présenté comme une absence certaine de contenu, et un succès partiel avec résultats ne signalait aucune source indisponible. `hasNoSource` n’avait pas de présentation dédiée.

### 4.2 Conditions corrigées

Après publication de la liste fusionnée issue du même `CatalogSearchOutcome`, sans seconde requête :

1. `hasNoSource` pose `noSearchSourceMessage` ;
2. sinon, le mode hors ligne conserve sa priorité et évite les doubles messages ;
3. sinon, `isTotalFailure && !displayableFailures.isEmpty` pose `searchError` ;
4. sinon, `succeededCount > 0 && !displayableFailures.isEmpty` pose `searchWarning`.

Les fonctions `twitchSearch` et `iptvSearch`, leurs contrats et leur fusion sont inchangés.

### 4.3 Présentation finale

| Situation | État final statique |
|---|---|
| Succès complet avec résultats | Résultats affichés, aucun avertissement. |
| Succès complet sans résultat | État vide normal. |
| Succès partiel avec résultats | Tous les résultats Stremio/IPTV/Twitch disponibles sont conservés ; texte discret non focusable « Some addons couldn't be reached. ». |
| Succès partiel sans résultat | État `.empty` contenant le message « No results… » et l’indisponibilité partielle, avec « Try again » ; pas une absence certaine ni une erreur totale. |
| Échec total sans résultat | État `.error` plein avec « Try again ». |
| Échec total avec résultats IPTV/Twitch | Résultats conservés et `MediaErrorView` inline avec « Try again » au-dessus ; ils ne sont pas masqués. |
| Aucune source applicable | Message dédié dans un état `.empty`, ou notice dédiée si d’autres univers fournissent des résultats ; le bandeau réseau est supprimé pour ne pas confondre cette situation avec une panne. |
| Hors ligne | Bandeau/état hors ligne existant ; il masque l’avertissement partiel pour éviter une duplication si la connectivité change après la réponse. |
| Annulation / réponse obsolète | Aucune publication grâce aux gardes de tâche, de terme et de génération ; les échecs `.cancelled` ne sont pas affichables. |

### 4.4 Identité des recherches et Retry

- `retrySearch()` capture **de manière synchrone**, à l’activation, `searchGeneration` et `term`.
- `performSearch(generation:query:)` refuse toute opération dont la génération ou le terme n’est plus courant.
- Les gardes sont présentes après le debounce, après `refreshAddons`, après les trois requêtes et avant le prefetch des logos.
- `.onDisappear` incrémente la génération, réinitialise `searching` et annule le prefetch ; une Task de Retry non structurée ne peut donc plus publier après disparition.
- Le `defer` ne réinitialise `searching` que pour la génération et le terme qui le possèdent.
- La réinitialisation des messages reste après le debounce pour éviter un flash d’état vide ; le SWR et le debounce de 500 ms sont conservés.

## 5. Cohérence UI, focus et accessibilité

- Aucun composant partagé, token, couleur, style de bouton ou système de focus n’a été modifié.
- Les avertissements partiels avec résultats sont des textes `caption1` non focusables, avec `fixedSize(horizontal: false, vertical: true)` et regroupement VoiceOver ; ils ne volent pas le focus Siri Remote et ne bloquent pas les cartes.
- Les états pleins réutilisent `EnglobedMessageStateView` ; l’erreur totale inline réutilise `MediaErrorView` et son bouton natif focusable.
- L’absence de source utilise `.empty`, pas `.error` ou `.offline`.
- Les priorités `error ?? partialLoadWarning` côté Versions et `noSearchSourceMessage` / hors ligne / erreur / partiel côté Search évitent les doubles messages.
- La revue tvOS statique ne couvre pas le rendu réel : focus initial, parcours Siri Remote, VoiceOver, Dynamic Type et Reduce Transparency restent à recetter.

## 6. Vérifications statiques effectuées

- Relecture intégrale des quatre fichiers Swift modifiés et de tous les appelants de `SearchResultsGrid`, `VersionsView`, `load(refresh:)` et `requestOpen`.
- Revue des contrats `AddonResult.swift`, `CatalogServiceLive.swift`, `StreamServiceLive.swift`, `AddonManifest.swift` et des tests G1 existants, **sans les exécuter**.
- Cas examinés : réponses avec listes vides, options dupliquées, options non playables tvOS, échecs partiels/totaux, réponses tardives, annulations, générations supplantées et Retry successifs.
- Recherche rapide : le terme et la génération sont revérifiés avant toute publication ; deux Retry sur le même terme ne peuvent pas publier dans le désordre.
- Compteurs : succès addon, lignes dédoublonnées et versions playables tvOS ne sont plus interchangeables.
- Absence de duplication : fusions et dédoublonnages inchangés ; messages partiels, totaux, hors ligne et absence de source mutuellement priorisés.
- `git -c core.whitespace=cr-at-eol diff --check` propre après les corrections de code.
- Aucun marqueur de conflit, aucun artefact de build, aucun fichier Swift modifié ne dépasse 500 lignes.
- Diff limité aux quatre fichiers Swift ci-dessus avant documentation ; aucun changement dans `Packages/StremioKit`, `Packages/IPTVKit`, `Packages/TwitchKit`, `TV/Localization` ou `scripts/localization`.

Ces contrôles sont statiques et ne constituent ni une compilation ni des tests fonctionnels.

## 7. Fichiers modifiés ou créés

| Fichier | Changement |
|---|---|
| `TV/Sources/Versions.swift` | Addons applicables, succès par identifiant, conditions total/partiel, états séparés et garde de l’auto-ouverture. |
| `TV/Sources/VersionsView+UI.swift` | Avertissement partiel non bloquant, vide partiel et absence de source distincts. |
| `TV/Sources/SearchView.swift` | Exploitation de `hasNoSource` / succès / échecs affichables, avertissement partiel et identité génération + terme. |
| `TV/Sources/SearchView+Results.swift` | États vide/partiel/total/absence de source et notices inline sans masquer les résultats. |
| `docs/audits/stremio-phase-2c-g1-followup.md` | Présent rapport. |
| `docs/validation.md` | Entrée additive datée, limites et renvoi vers la recette. |

## 8. Risques restants

1. **Compilation non vérifiée :** syntaxe Swift, isolation `MainActor`, initialiseur memberwise de `SearchResultsGrid`, pattern de `.addonEmpty`, propriétés `@State` et signatures tvOS 26.6 doivent être confirmés par Xcode.
2. **Localisation :** les nouvelles clés `Aucun addon compatible avec ce contenu.` et `Aucun catalogue d'addon ne permet cette recherche.` passent par `L(...)`, mais les catalogues n’ont pas été modifiés conformément au périmètre ; elles utilisent donc leur texte de repli en attendant un lot de localisation explicite. Les clés G1 anglaises existantes conservent leur limite connue.
3. **Recette réseau réelle :** les manifests et les temps de réponse réels des addons peuvent révéler des cas non visibles statiquement, notamment réponses tardives et annulations concurrentes.
4. **Focus tvOS :** la place du `MediaErrorView` inline en échec total avec résultats IPTV/Twitch et la lecture VoiceOver des notices doivent être vérifiées sur Apple TV.
5. **Limites G1 conservées :** `LiveStreamService.collect` replie toujours les échecs sur `[]` pour la lecture rapide ; seuls les écrans Versions/Search détaillent les erreurs dans leur périmètre. Les erreurs Twitch/IPTV restent selon leurs contrats inchangés et ne sont pas agrégées dans l’avertissement Stremio.
6. **Aucun test automatisé ajouté ou exécuté :** les scénarios ci-dessous sont une préparation de recette, pas une preuve de comportement.

## 9. Recette manuelle préparée — non exécutée

### 9.1 Versions

| ID | Scénario | Résultat attendu |
|---|---|---|
| G1F-V01 | Tous les addons répondent avec des versions | Versions progressives, ordre/filtres/sélection conservés, aucun avertissement. |
| G1F-V02 | Tous répondent sans version | État vide normal, pas une erreur. |
| G1F-V03 | Un addon répond avec des versions, un autre échoue | Versions disponibles conservées et message partiel discret. |
| G1F-V04 | Un addon répond vide, un autre échoue | État vide accompagné d’une indisponibilité partielle, pas un échec total ; « Search again » disponible. |
| G1F-V05 | Tous échouent | Véritable état d’erreur avec « Try again ». |
| G1F-V06 | Aucun addon compatible | Message dédié dans un état distinct, pas une erreur réseau. |
| G1F-V07 | Annulation pendant le chargement, y compris après une première réponse | Aucun message parasite, aucune publication tardive ni ouverture automatique obsolète. |
| G1F-V08 | Retry après échec, puis Retry successifs/refresh rapprochés | Seule la dernière génération publie ; ancien message effacé, pas de double ouverture. |

### 9.2 Recherche

| ID | Scénario | Résultat attendu |
|---|---|---|
| G1F-S01 | Plusieurs addons retournent des résultats | Tous les résultats disponibles sont affichés, sans avertissement si aucun échec. |
| G1F-S02 | Un addon échoue, les autres retournent des résultats | Résultats conservés et avertissement discret, sans perte de focus sur les cartes. |
| G1F-S03 | Un addon échoue, les autres retournent zéro résultat | État vide avec indication partielle et « Try again », pas une absence certaine. |
| G1F-S04 | Tous les addons répondent sans résultat | État vide normal, sans avertissement. |
| G1F-S05 | Tous les addons échouent | État d’erreur avec « Try again » ; si IPTV/Twitch fournit des résultats, ils restent visibles avec l’erreur inline. |
| G1F-S06 | Aucune source applicable | Message dédié distinct, pas une panne réseau, y compris si la connectivité change. |
| G1F-S07 | Recherche annulée ou écran quitté pendant les requêtes | Aucun message parasite ni résultat obsolète publié. |
| G1F-S08 | Saisie rapide, réponses dans le désordre et Retry successifs sur le même terme | Seule la dernière génération/term publie ; pas de duplication de résultats ou de messages. |

## 10. Confirmation de non-validation

**Aucune compilation, aucun type-checking Swift, aucun test automatisé, aucun build IPA, aucune CI et aucune recette Apple TV n’ont été exécutés. Aucun commit et aucun push n’ont été effectués.** Les corrections sont déclarées statiquement écrites, pas compilées, testées ou validées sur appareil.
