# EnglobeD — Roadmap technique & UX/UI

> **Document de pilotage** — version 1.1 (stratégie « validation différée »)<br>
> **Date de référence de l'audit :** 30 décembre 2026<br>
> **Révision de stratégie :** 30 décembre 2026 — développement intégral des phases 1 à 5 sans attendre la compilation ; toutes les validations d'exécution sont regroupées en Phase 6 (voir §3.5)<br>
> **Branche auditée :** `main`<br>
> **HEAD audité :** `0e477c7` — `build(deps): met a jour AetherEngine 7.85.0 -> 7.87.0`<br>
> **État Git rapporté :** working tree propre, synchronisé avec `origin/main`<br>
> **Synchronisation après push :** 30 décembre 2026 — LOT 2.2, LOT 2.5 et LOT 3.1 à 3.6 poussés sur `origin/main` ; HEAD de code de référence `bf49d00`<br>
> **Statut de validation initial :** migration AetherEngine 7.87.0 non compilée et non testée sur ce HEAD.

---

## 1. Vision et objectifs

EnglobeD est une application native Apple TV construite avec SwiftUI et organisée en packages. Elle rassemble plusieurs univers multimédias : Stremio, IPTV/Direct, Twitch, YouTube et YouTube Music. Le lecteur repose sur AetherEngine.

La roadmap vise à faire évoluer le projet sans sacrifier sa stabilité ni ses fonctionnalités existantes.

### Objectifs stratégiques

1. **Stabilité et confiance :** établir une baseline de compilation, de tests et de recette pour le HEAD intégrant AetherEngine 7.87.0.
2. **Fiabilité fonctionnelle :** valider les parcours récemment modifiés et corriger les défauts reproductibles.
3. **Architecture durable :** réduire la duplication et clarifier les responsabilités sans refactoring cosmétique.
4. **Cohérence UX/UI :** construire une expérience tvOS homogène, lisible à distance et adaptée à la Siri Remote.
5. **Qualité du lecteur :** exploiter les capacités du moteur sans introduire de régression audio/vidéo.
6. **Observabilité :** rendre les problèmes de lecture, de navigation et de chargement plus faciles à diagnostiquer.

### Principes non négociables

- Le code et les comportements réellement présents priment sur la documentation et les hypothèses.
- Toute API AetherEngine doit être vérifiée dans la version effectivement résolue.
- Aucun test ne doit être désactivé pour faire passer la CI.
- Aucun comportement existant ne doit être supprimé sans justification et validation.
- Un refactoring doit apporter un bénéfice démontrable : lisibilité, testabilité, robustesse ou performance.
- Ne pas imposer une limite arbitraire de lignes par fichier. Découper selon les responsabilités.
- Ne pas uniformiser les interfaces au détriment des besoins propres à chaque univers.
- Une revue statique ne vaut pas recette sur simulateur ou Apple TV physique.
- Les changements non compilés doivent être explicitement marqués **non validés**.
- Les lots doivent rester petits, cohérents, réversibles et vérifiables.

---

## 2. État initial connu

Les informations ci-dessous proviennent de l'audit statique communiqué le 30 décembre 2026. Elles doivent être revalidées au début de chaque session de travail.

### 2.1 État Git et validation

| Élément | État rapporté |
|---|---|
| Branche | `main` |
| HEAD | `0e477c7` |
| Working tree | Propre |
| AetherEngine | `7.87.0`, pin exact dans les wrappers SPM |
| Dernier run CI sur HEAD | Aucun |
| Dernier run rapporté | Annulé |
| Dernier succès rapporté | `3705e9b`, 28 décembre 2026 |
| Build local / appareil | Non effectué lors de l'audit |
| Recette Apple TV | Non effectuée lors de l'audit |

**Risque initial majeur :** le commit qui introduit AetherEngine 7.87.0 n'a pas encore de preuve de compilation, de tests ni de recette sur appareil.

### 2.2 Architecture rapportée

- `TV/Sources/` : application SwiftUI, shell, navigation, lecteur et univers fonctionnels.
- `Packages/EnglobeDCore/` : logique métier/pure et utilitaires partagés.
- `Packages/StremioKit/` : intégration Stremio.
- `Packages/IPTVKit/` : IPTV, M3U, Xtream, XMLTV et SQLite.
- `Packages/TwitchKit/` : intégration Twitch.
- `Packages/YouTubeKit/` : clients et résolution YouTube.
- `Packages/YouTubeMusicKit/` : intégration YouTube Music.
- `Packages/AetherEngineFeatures/` et `Packages/AetherEngineHeights/` : wrappers SPM vers AetherEngine distant.

L'audit rapporte environ 393 fichiers Swift dans `TV/Sources/`, environ 396 dans `Packages/` et 138 fichiers de test. Ces chiffres sont indicatifs et doivent être recalculés si nécessaire.

### 2.3 AetherEngine 7.87.0

L'audit rapporte que les symboles publics utilisés par EnglobeD sont compatibles avec 7.87.0 et que les changements de comportement du moteur sont majoritairement automatiques.

Nouveautés/évolutions à surveiller :
- améliorations du traitement Dolby Vision sur certains chemins logiciels ;
- améliorations live/zapping et HLS ;
- changements autour du changement de piste audio en direct ;
- évolution de l'état de lecture en cas d'échec en cours de lecture ;
- améliorations de déentrelaçage et de certains traitements d'image ;
- API `PictureInPictureSession` ;
- option `upscaleYieldsToAtmos` ;
- `setLineArt(_:)` à chaud ;
- propriété `switchesAudioInPlace`.

Aucune adaptation applicative n'a été identifiée comme obligatoire par l'audit statique. Cela ne constitue pas une preuve de fonctionnement : compilation et recette restent indispensables.

### 2.4 Points techniques signalés

- Les 138 fichiers de tests n'ont pas été exécutés sur le HEAD audité.
- Codemagic ne lance, selon l'audit, que 4 des 6 suites de packages.
- Six fichiers dépassent 500 lignes ; ils doivent être évalués par responsabilité, sans objectif mécanique de taille.
- `Package.resolved` n'est pas commité selon l'audit ; évaluer l'intérêt d'une résolution reproductible et la convention du dépôt.
- Des tests de non-régression autour de `makeLoadOptions()` sont absents ou insuffisants selon l'audit.
- Le README référence un commit obsolète.
- Le chemin YouTube Legacy/Roadmap nécessite une décision et une validation.

### 2.5 Points UX/UI signalés

- 18 appels `Theme.font` coexistent avec 317 appels `Design.font` selon le comptage de l'audit.
- 5 usages `mediaFocus` et 2 usages `focusLift` restent à examiner.
- Un style violet de focus pour Live TV est une exception produit documentée : ne pas le supprimer sans décision.
- Plusieurs vues de contenu, skeletons et états vides/erreur semblent dupliqués.
- La refonte Stremio (fiches/versions), la refonte Direct et les évolutions YouTube n'ont pas encore été recettées.
- La recherche YouTube Music utilise un `TextField` custom ; comparer son UX au composant système avant toute migration.
- Aucune validation visuelle réelle n'a été faite lors de l'audit.

---

## 3. Gouvernance et méthode de livraison

### 3.1 Cycle obligatoire d'un lot

Pour chaque lot :

1. **Relecture du périmètre** : objectifs, exclusions et dépendances.
2. **Inspection** : état Git, fichiers, symboles, tests, documentation et conventions.
3. **Diagnostic** : faits vérifiés, hypothèses, risques et proposition d'approche.
4. **Plan d'implémentation** : fichiers à modifier et critères d'acceptation.
5. **Accord humain** pour les changements d'architecture, de comportement ou de portée importante.
6. **Implémentation ciblée**.
7. **Validation adaptée** : tests, build, contrôles statiques, revue manuelle ou recette appareil.
8. **Documentation** : mise à jour des résultats et limitations.
9. **Compte rendu** : changements, preuves, risques restants et statut.

### 3.2 Statuts de validation (système v1.1)

Utiliser exclusivement des statuts explicites :

- `NOT_STARTED` : pas commencé.
- `IN_PROGRESS` : en cours.
- `IMPLEMENTED` : modifications réalisées.
- `STATICALLY_REVIEWED` : vérification statique effectuée.
- `NOT_RUN` : tests/validations non exécutés.
- `BLOCKED` : blocage réel (dépendance, environnement, décision).
- `PASSED` : validation réellement exécutée et réussie.
- `FAILED` : validation exécutée et échouée.

Règles :

- **Une tâche peut cumuler plusieurs statuts** : `IMPLEMENTED` + `NOT_RUN` est le cas nominal de la validation différée.
- **Ne jamais transformer automatiquement `IMPLEMENTED` en `PASSED`** : seul un résultat d'exécution consigné fait passer à `PASSED`.
- `STATICALLY_REVIEWED` ne vaut ni compilation ni recette.
- Tout lot modifié consigne dans son compte rendu : fichiers modifiés, dépendances impactées, risques de compilation, risques fonctionnels, tests nécessaires, vérifications reportées à la Phase 6 (alimentation du registre §3.5).

### 3.3 Preuves minimales

Pour un changement Swift :
- fichiers et symboles modifiés ;
- commande de build/test exacte ;
- environnement et version Xcode/Swift ;
- résultat exact ;
- tests exécutés et non exécutés ;
- limites de validation.

Pour un changement UX/UI :
- écran et parcours concernés ;
- état avant/après, idéalement captures ;
- navigation focus/Siri Remote ;
- états chargement, vide et erreur ;
- lisibilité à distance ;
- validation simulateur et/ou Apple TV physique.

### 3.4 Stratégie de branches

- Ne pas travailler directement sur `main` pour un lot significatif, sauf convention explicite déjà établie dans le dépôt.
- Créer une branche de travail dédiée à partir du HEAD vérifié.
- Ne jamais écraser des changements locaux.
- Avant toute opération Git destructive, demander confirmation.
- Ne pas créer de commit ni pousser sans autorisation explicite.
- Ne jamais pousser sur `main` sans demande explicite.
- Un lot doit être facilement revertable.

### 3.5 Stratégie de validation différée (v1.1 — 30 décembre 2026)

**Décision :** poursuivre l'intégralité des phases 1 à 5 sans disposer d'un environnement macOS/Xcode, puis exécuter une campagne globale de compilation, tests, correction et non-régression en **Phase 6**. L'absence de Xcode est une contrainte de validation, pas un motif d'arrêt du développement.

Conséquences :

- **Le code Swift peut être modifié** (vues, services, packages, tests) lorsque le lot le demande, dans le respect des principes non négociables (§1).
- **Les tests continuent d'être écrits et maintenus**, mais tout test non exécuté reste `NOT_RUN` — jamais considéré comme réussi. Aucun test n'est supprimé pour faciliter l'environnement.
- **Les validations d'exécution sont reportées à la Phase 6** : compilation de toutes les variantes, six suites de tests, tests fonctionnels, recette Apple TV, vérifications UX/UI.
- **Registre central obligatoire** : `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` recense les problèmes potentiels, les validations reportées, leur priorité et leurs conditions de résolution. Il est alimenté à chaque lot et revu avant d'entrer en Phase 6.
- **Aucun déploiement final** n'est autorisé tant que les problèmes critiques (P0/P1 du registre) ne sont pas résolus.
- Les refactorings restent **progressifs et réversibles** : sans filet de compilation, les lots volumineux sont découpés en sous-étapes relues statiquement.

---

# 4. Roadmap détaillée

## PHASE 0 — Baseline et stabilisation AetherEngine 7.87.0

**Priorité : P0 — Bloquant pour la livraison, non bloquant pour le développement (v1.1)**<br>
**But :** obtenir une baseline fiable. Depuis la révision v1.1, les LOT 0.2 et 0.4 sont **reportés à la Phase 6** et le LOT 0.3 est **non bloquant** : les phases 1 à 5 poursuivent sans attendre la baseline.

### LOT 0.1 — Préparation de la validation de la migration

**Objectif :** préparer les conditions de validation du HEAD sans prétendre qu'un build a été réalisé.

Travaux :
- vérifier le HEAD et le working tree ;
- confirmer les pins AetherEngine 7.87.0 dans les deux wrappers ;
- inspecter les workflows GitHub Actions, Bitrise et Codemagic ;
- comparer les commandes et destinations de build ;
- vérifier les schemes, targets, configurations et variables d'environnement ;
- vérifier la matrice des six packages et leurs commandes de test ;
- relever les secrets/variables nécessaires sans afficher leur valeur ;
- préparer les commandes exactes à exécuter sur un environnement macOS/Xcode compatible ;
- identifier les contrôles réalisables sans compilation ;
- préparer la checklist de recette Apple TV ;
- documenter les limites dues à l'absence de build local.

Livrables :
- matrice CI des plateformes ;
- procédure de build reproductible ;
- procédure de tests par package ;
- checklist de recette lecteur ;
- liste des blocages et prérequis.

Critères d'acceptation :
- aucune affirmation de build/test non réalisé ;
- commandes et schemes vérifiés dans le dépôt ;
- versions et variables requises documentées ;
- aucun changement de code applicatif ;
- working tree propre ou changements explicitement autorisés et documentés.

#### Suivi — session du 30 décembre 2026

**Statuts (correction du 30 décembre 2026, à la demande de l'utilisateur) :**
- **Préparation documentaire : `IMPLEMENTED`** — livrables produits et poussés sur `main` (commits `c8fb55c`, `5dff32e`) ;
- **Contrôles statiques : `STATICALLY_REVIEWED`** — exécutés et réussis (parité localisation 364 clés / 15 catalogues, JSON valide, `git diff --check` propre, présence lexicale 61/61 symboles et 25/25 options dans le tag upstream 7.87.0) ;
- **Validations nécessitant Xcode : `NOT_RUN`** — aucune compilation, aucun test Swift, aucune recette ; **les validations techniques de l'application ne sont pas réussies**.

Résultats réellement obtenus (preuves : `docs/validation/LOT-0.1-PREPARATION.md` et `docs/validation/LOT-0.1-TEST-MATRIX.md`, poussés sur `main` — commits `c8fb55c` et `5dff32e`) :
- état Git vérifié : HEAD `0e477c7` identique à `main`/`origin/main`, working tree propre au démarrage ;
- wrappers inspectés : pin `exact: "7.87.0"` confirmé dans les deux, traits confirmés, mécanisme de swap Heights documenté ;
- usages recensés : 36 fichiers importateurs, 61 symboles `engine.*`, 25 options `LoadOptions` ;
- vérification lexicale contre le tag upstream 7.87.0 : 61/61 symboles et 25/25 options présents (présence lexicale, pas un type-check) ;
- six suites inventoriées : 141 fichiers de test, commandes préparées, aucune exécutée ;
- contrôles statiques exécutés : parité localisation (364 clés / 15 catalogues), JSON valide, `git diff --check` propre ;
- commandes Mac du LOT 0.2 et checklist recette Apple TV préparées.

Risques nouveaux ou confirmés :
- **P1** : `codemagic.yaml` ne lance que 4 des 6 suites (manquent YouTubeMusicKit et TwitchKit) — confirmé ;
- **P1** : HEAD `0e477c7` toujours sans aucune preuve de build/test/recette ;
- **P2** : `build-ipa.yml` en `workflow_dispatch` uniquement (pas de CI automatique sur push/PR) ;
- **P2** : `README.md:9` référence un commit obsolète (`c2d2045`) ;
- **P2** : absence de `Package.resolved` confirmée (dépendances transitives flottantes) ;
- **P3** : comptages focus de §2.5 périmés (3 appels `mediaFocus` / 1 `focusLift` constatés vs 5 / 2 annoncés) ;
- **P3** : divergence de pilotage — le présent journal marquait tout « À faire » alors que `docs/validation.md` documente des travaux mergés (convergence YouTube, DS-2, phases 1A–1F, R9/R10/R13) ; **traité en v1.1** par le journal par lot (§7) fondé sur ces preuves;
- **Contradiction Git résolue** : le présent fichier existait hors de `main` (introduit par `2449505` sur `vibe/add-roadmap-ux-ui-a8faa7`) ; restauré à l'identique puis poussé sur `main` (commit `c8fb55c`, 30 décembre 2026).

Dépendances identifiées : LOT 0.2 requiert un Mac avec Xcode 27+ et SDK tvOS 26.6, un clone complet (ou `BUILD_NUMBER` fixé) et le réseau pour la résolution SPM ; les suites StremioKit et YouTubeMusicKit résolvent `YouTubeKit` en local.

Conditions d'exécution du LOT 0.2 (désormais intégré à la Phase 6, stratégie v1.1) : environnement Mac vérifié (`xcodebuild -version`, SDK tvOS 26.6) ; exécution consignée dans `docs/validation.md` (SHA, versions, commandes, logs) — voir les commandes préparées en `docs/validation/LOT-0.1-PREPARATION.md` §7.

### LOT 0.2 — Build et tests sur environnement compatible

**Statut (v1.1) : `BLOCKED` — reporté à la Phase 6** (aucun environnement macOS/Xcode disponible ; commandes préparées en `docs/validation/LOT-0.1-PREPARATION.md` §7).

**Objectif :** établir la première preuve de compilation et de tests sur `0e477c7` ou le HEAD alors confirmé.

Travaux :
- installer/utiliser la toolchain Xcode requise ;
- résoudre les packages ;
- compiler les configurations réellement utilisées ;
- exécuter les six suites de tests ;
- produire l'IPA si l'environnement et les certificats le permettent ;
- comparer les résultats au dernier build connu ;
- analyser chaque échec avant correction.

Critères d'acceptation :
- build réussi pour les configurations supportées ;
- six suites exécutées ;
- aucun test désactivé ;
- résultats et logs archivés ;
- échecs connus documentés et classés.

### LOT 0.3 — Alignement CI/CD

**Statut (v1.1, ajusté le 30 décembre 2026) : `BLOCKED` — accès CI indisponible** : ne pas lancer ce lot ni modifier les workflows Codemagic, GitHub Actions ou Bitrise. À réévaluer ultérieurement ; **ne bloque pas les développements**.

**Objectif :** éviter qu'une plateforme omette des suites ou valide un périmètre différent.

Travaux :
- ajouter YouTubeMusicKit et TwitchKit à Codemagic si l'analyse confirme leur absence ;
- comparer GitHub Actions, Bitrise et Codemagic ;
- aligner les versions de toolchain et commandes pertinentes ;
- vérifier les déclencheurs, conditions, caches et artefacts ;
- éviter les duplications de workflow inutiles ;
- ajouter des contrôles de cohérence si pertinents.

Critères d'acceptation :
- les six packages sont couverts par les workflows requis ;
- les différences entre plateformes sont documentées ;
- un run CI complet est vert ;
- aucun secret n'est exposé dans les logs.

### LOT 0.4 — Recette AetherEngine sur Apple TV

**Statut (v1.1) : `BLOCKED` — reporté à la Phase 6** (checklist prête en `docs/validation/LOT-0.1-PREPARATION.md` §9).

**Objectif :** vérifier les comportements du moteur sur appareil réel.

Checklist :
- lecture HLS et IPTV ;
- démarrage, pause, reprise et stop ;
- seek avant/arrière ;
- zapping et changement de chaîne ;
- flux HEVC et HDR disponibles ;
- Dolby Vision, profils et chemin FEL lorsque le matériel/flux le permet ;
- TrueHD et DTS:X avec configuration audio compatible ;
- changement de piste audio ;
- sous-titres externes et embarqués pris en charge ;
- stabilité sur lecture prolongée ;
- reprise après interruption ;
- PiP si supporté ;
- mémoire, fluidité et erreurs.

Critères d'acceptation :
- résultats par format, matériel et configuration ;
- anomalies reproductibles documentées ;
- aucune compatibilité revendiquée sans test correspondant.

---

## PHASE 1 — Fiabilisation fonctionnelle

**Priorité : P1 — Haute**<br>
**Mode v1.1 :** les corrections et fiabilisations statiques poursuivent ; les **recettes sur appareil sont reportées à la Phase 6** (statut `NOT_RUN` tant qu'elles ne sont pas exécutées).

### LOT 1.1 — Recette Stremio

- vérifier accueil, découverte, recherche et navigation ;
- vérifier fiches de contenu et versions ;
- vérifier chargement des métadonnées et images ;
- vérifier sélection de source et passage au lecteur ;
- vérifier états vides, erreurs et résultats partiels ;
- vérifier retour arrière et conservation du contexte ;
- vérifier focus sur les parcours à la télécommande.

Critères : parcours critiques validés, anomalies enregistrées, pas de régression connue.

### LOT 1.2 — Recette IPTV / Direct

- vérifier import M3U et Xtream ;
- vérifier guide XMLTV et correspondance des programmes ;
- vérifier favoris, catégories et recherche ;
- vérifier navigation dans le guide ;
- vérifier zapping, reprise et erreurs de flux ;
- vérifier performances sur listes importantes ;
- vérifier cohérence entre guide, fiche programme et lecteur.

Critères : parcours principaux validés avec jeux de données représentatifs, y compris listes volumineuses.

### LOT 1.3 — Recette YouTube

- cartographier les chemins Legacy et Roadmap ;
- comparer leurs fonctionnalités ;
- vérifier recherche, navigation, pages et lecture ;
- vérifier sessions et erreurs d'authentification si applicables ;
- vérifier pagination, annulation et changements rapides de requête ;
- identifier les fonctionnalités uniques de chaque chemin.

Critères : matrice de parité documentée et décision d'architecture préparée avant suppression de code.

### LOT 1.4 — Recette YouTube Music

- vérifier navigation et recherche ;
- vérifier albums, artistes, playlists et titres ;
- vérifier file d'attente et commandes ;
- vérifier reprise, erreur et changement de contexte ;
- vérifier métadonnées et visuels ;
- vérifier comportement en navigation rapide.

### LOT 1.5 — Recette Twitch

- vérifier parcours d'accès et navigation ;
- vérifier résolution et démarrage de flux ;
- vérifier erreurs, indisponibilité et reconnexion ;
- vérifier les interactions liées au compte si présentes ;
- éviter toute modification hors périmètre sans nécessité démontrée.

### LOT 1.6 — Fiabilité transversale

- auditer les états de chargement, vide, erreur et succès partiel ;
- vérifier annulation des tâches ;
- vérifier les courses entre requêtes ;
- vérifier la cohérence des données après changement d'écran ;
- vérifier les erreurs réseau et reprise ;
- vérifier les logs et la redaction des données sensibles.

---

## PHASE 2 — Architecture et dette technique

**Priorité : P1 — Haute**

### LOT 2.1 — Convergence YouTube

Étapes :
1. cartographier les deux architectures ;
2. comparer services, stores, modèles, vues et tests ;
3. identifier la source de vérité ;
4. construire une matrice de parité fonctionnelle ;
5. proposer une architecture cible ;
6. obtenir validation humaine ;
7. migrer par petites étapes ;
8. supprimer les anciens chemins uniquement après tests et recette.

Critères :
- un seul chemin de production clairement identifié ;
- aucune fonctionnalité perdue ;
- tests adaptés ;
- documentation à jour.

### LOT 2.2 — Refactoring des fichiers volumineux

**Statut (30 décembre 2026) : `IMPLEMENTED` (statique) + `STATICALLY_REVIEWED` + `NOT_RUN` — les 6 fichiers de la liste sont traités (5 découpes + 1 statu quo documenté)**. Increments 1–2 commités `150ffc2`, 3 commité `82cc63b`, 4 commité `8035f8b`, 5–6 commités `bf49d00`, tous poussés sur `origin/main`. Détails, preuves et bilan dans `docs/audits/lot-2-2-refactoring-fichiers-volumineux.md` :
- **Increment 1** : `StremioKitTests.swift` 737 → 395 lignes ; helpers partagés extraits dans `HomeCatalogTestSupport.swift` (181) et tests home dans `HomeRowsStreamTests.swift` (171) ; intégrité prouvée (657 lignes de contenu identiques, 24 `@Test` preserved, symboles uniques, scopes `private` respectés).
- **Increment 2** : `YouTubeResolverTests.swift` 542 → 282 lignes ; support partagé `YouTubeResolverTestSupport.swift` (120, `MockHTTP` utilisé par 8 autres fichiers), `YouTubeResolverProgressiveTests.swift` (73), `YouTubeResolverReportingTests.swift` (89) ; intégrité prouvée (471 lignes identiques, 18 `@Test` preserved).
- **Increment 3** : `CatalogServiceLive.swift` (**production**) découpé en 3 fichiers — `CatalogPageCache.swift` (104 lignes), `LiveCatalogService.swift` (496), `LiveMetaService.swift` (147) ; option A validée par l'utilisateur ; intégrité prouvée (687 lignes de contenu identiques, types définis une fois, consommateurs inchangés, aucun `fileprivate`).
- **Increment 4** : `XMLTVParser.swift` (**production**) découpé en 2 fichiers — `XMLTVParser.swift` conservé (262 lignes, extension `String` déplacée en restant `private`) + `XMLTVDelegate.swift` (398, delegate + `XMLTVDate`) ; option A validée : **unique changement = visibilité `XMLTVDelegate`** (private→interne au module), prouvé par comparateur exhaustif (615 lignes de contenu, seules les 2 variantes de la déclaration diffèrent) ; API publique et consommateurs inchangés.
- **Increment 5** : `YouTubeResolver.swift` — **option B validée par l'utilisateur (statu quo documenté)** : couplage private acté comme justifié (type unique de 538 lignes, 9 membres privés inter-appelés, pattern `YouTubeResolver+Diagnostics.swift` existant) ; aucune modification de code ; réduction algorithmique de `stream` (~215 lignes) à arbitrer séparément en Phase 6.
- **Increment 6** : `XtreamClient.swift` (**production**) découpé en 2 fichiers — `XtreamClient.swift` conservé (404 lignes, acteur intact) + `XtreamDTOs.swift` (113, 6 DTOs + `parseXtreamDate` privée) ; option A validée, **zéro changement de visibilité**, intégrité stricte prouvée (475 lignes de contenu strictement identiques, scope `private` préservé).
- **Bilan** : liste des 6 fichiers traitée — 5 découpes + 1 statu quo documenté (`YouTubeResolver`, option B validée) ; point résiduel hors liste : `ContentState.swift` (RP-22/C6) ; toutes les validations restent `NOT_RUN` (Phase 6, RS-05 ouvert). Déplacements purs, aucun comportement modifié ; compilation et tests `NOT_RUN` (Phase 6, risque RS-05 ouvert).

Fichiers signalés :
- `CatalogServiceLive.swift` (~739 lignes) ;
- `StremioKitTests.swift` (~737 lignes) ;
- `XMLTVParser.swift` (~659 lignes) ;
- `YouTubeResolverTests.swift` (~542 lignes) ;
- `YouTubeResolver.swift` (~538 lignes) ;
- `XtreamClient.swift` (~516 lignes).

Pour chaque fichier :
- analyser les responsabilités ;
- mesurer le couplage ;
- identifier les frontières naturelles ;
- proposer le découpage ;
- préserver les API publiques ;
- ajouter/adapter les tests ;
- comparer le comportement avant/après.

Ne pas découper si le bénéfice est faible.

### LOT 2.3 — Mutualisation des états UI

**Statut (31 décembre 2026) : `IMPLEMENTED` (statique/documentaire — développement clos, 4/4 sous-lots traités) + `NOT_RUN` (recette Apple TV et gate Phase 6).** C4 clos par statu quo documenté (décision utilisateur `C4_CLOSE_AS_IS`, 31/12/2026) ; la clôture du développement ne vaut pas validation matérielle.

| Sous-lot | Statut | Preuves / notes |
|---|---|---|
| **C1 — ContentPresentationResolver** | `IMPLEMENTED` (statique) + `NOT_RUN` (recette Apple TV et gate Phase 6) | Helper présent : `Packages/EnglobeDCore/Sources/EnglobeDCore/ContentPresentationResolver.swift` ; trois appelants migrés : `TV/Sources/Home.swift:92`, `TV/Sources/DetailView.swift:119`, `TV/Sources/LiveTV.swift:117` ; sept annotations `@Test` : `Packages/EnglobeDCore/Tests/EnglobeDCoreTests/ContentPresentationResolverTests.swift`. Commits `5fa3b5c` (helper + tests) et `6e4593e` (migration des appelants) sur `main`. **Exécution CI partielle réussie** au `7690411` : compilation par défaut et sept tests C1 explicitement verts, preuve consignée dans `docs/validation.md`. Recette Apple TV `NOT_RUN` ; le gate du lot reste en Phase 6. |
| **C2 — MusicNowPlayingState** | `IMPLEMENTED` (statique, revue indépendante acceptée) + `NOT_RUN` (recette Apple TV et gate Phase 6) | Fichier créé : `TV/Sources/MusicNowPlayingState.swift` (enum module-level, 3 cas `loading`/`empty`/`failed`, visibilité `internal`) ; trois consommateurs migrés : `TV/Sources/MusicNowPlayingStateView.swift:4`, `TV/Sources/MusicRoadmapStateView.swift:4`, `TV/Sources/MusicNowPlayingView.swift:73` ; ancien enum imbriqué `MusicNowPlayingStateView.State` supprimé (zéro référence résiduelle repo-wide) ; mapping `MusicPlaybackSession.Phase` strictement inchangé ; body SwiftUI inchangé (focus, accessibilité, Retry, rendu préservés). **Revue indépendante : ACCEPTÉ STATIQUEMENT. Exécution CI partielle réussie** au `7690411` : compilation par défaut et six suites SPM vertes, sans test C2 dédié ; preuve consignée dans `docs/validation.md`. Recette Apple TV `NOT_RUN` ; le gate du lot reste en Phase 6. |
| **C3 — Matrice accessibilité** | `IMPLEMENTED` (documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN` (recette Apple TV) | Matrice livrée : `docs/audits/lot-2-3-c3-matrice-accessibilite.md` (branche `vibe/lot-2-3-c3-ee7a97`, base `d7eabe5`, 30/12/2026). 11 composants d'états mutualisés inventoriés ; constats confirmés dans le code (fichier:ligne) ; 3 écarts documentés (É-1/RP-21 barres de progression, É-2 `MediaLoadingView` sans mask a11y, É-3/RP-19 états vide dupliqués) ; checklist recette Phase 6 en §6 du document. Aucun code Swift modifié ; recette device `NOT_RUN`. |
| **C4 — Découpage ContentState.swift** | `CLOSED_AS_IS` (statu quo documenté) | **Décision utilisateur `C4_CLOSE_AS_IS` (31/12/2026)** : `TV/Sources/ContentState.swift` (129 l.) conservé sans modification. Motifs : fichier sous le seuil de découpage du dépôt (~500 l.) ; 4 responsabilités identifiées (`NetworkReachability`, `SkeletonRow`, `HomeCatalogSkeletonList`, `ScreenContentState`) sans couplage technique significatif entre les blocs ; aucun bénéfice technique démontré par extraction (déplacement de déclarations à visibilité et comportement invariants dans le même module) ; risque RS-05 et coût documentaire disproportionnés par rapport au bénéfice. Audit d'arbitrage livré en session le 31/12/2026 (inventaire exhaustif des consommateurs : 12 fichiers pour `NetworkReachability` dont `TwitchLiveView` et `PlayerView+Live`, 5 pour `SkeletonRow`, 1 pour `HomeCatalogSkeletonList`, 4 pour `ScreenContentState`). **Aucun changement Swift, aucun changement de comportement, aucun découpage de fichier.** Critères de réouverture de C4 : (a) fichier dépassant environ 300 lignes ; (b) ajout d'une cinquième responsabilité ; (c) défaut de compilation Phase 6 lié à ce fichier. Volet C6 de RP-22 soldé ; volets C4 (Twitch) et C5 (icônes 32/34) inchangés. |

- inventorier les vues de contenu ;
- comparer les skeletons ;
- comparer les états vides et erreurs ;
- distinguer les variantes réellement métier ;
- définir les composants partagés ;
- documenter les paramètres et règles de focus ;
- migrer progressivement.

### LOT 2.4 — Reproductibilité des dépendances

**Statut (31 décembre 2026) : `IMPLEMENTED` (statique : injection script + documentation) + `STATICALLY_REVIEWED` + `NOT_RUN`** — arbitrage utilisateur « versionner `Package.resolved` » (Option A) rendu le 31/12/2026 ; audit et procédure livrés : `docs/audits/lot-2-4-dependances.md` ; `scripts/make-ipa.sh` injecte désormais le `Package.resolved` racine dans le workspace XcodeGen (avertissement s'il est absent) ; **fichier racine non généré** (toolchain Swift absente du sandbox) — génération initiale sur Mac requise (§5 de l'audit) ; aucune version de dépendance modifiée ; `.gitignore` et CI inchangés (justifiés dans l'audit) ; RP-05/RS-07 ouverts jusqu'à preuve de build, VD-11 reste Phase 6.

- vérifier les pratiques SPM du dépôt ;
- déterminer si `Package.resolved` doit être versionné ;
- contrôler les résolutions transitives ;
- documenter la stratégie de mise à jour ;
- éviter les changements de versions non liés au lot.

**Fiche de lancement (préparée le 31 décembre 2026 — lot lancé le 31/12/2026 après arbitrage utilisateur ; voir statut ci-dessus) :**

- **Objectif** : rendre les builds reproductibles à date en arbitrant le versionnement de `Package.resolved` (absent du dépôt, RP-05) et en documentant la stratégie de mise à jour des dépendances SPM.
- **Périmètre** : pratiques SPM du dépôt (`Packages/`, `project.yml`) ; décision sur `Package.resolved` ; contrôle des résolutions transitives (constat consigné dans `docs/validation.md` au 30/12/2026 : FFmpegBuild 4.2.2 → 4.4.0, LibDovi 2.2.0 → 2.3.0, LibTrueHD 3.2.1 → 3.3.0 résolues au build via planchers `upToNextMinor` amont ; SMBClient 0.3.1 inchangé) ; stratégie de mise à jour. Hors périmètre : tout changement de version non lié au lot.
- **Dépendances** : décision utilisateur requise (versionner ou non `Package.resolved`) ; VD-11 (résolution effective des dépendances transitives et consignation des versions liées, Phase 6 étape 2, `BLOCKED`) ; RS-07 et RP-05 ouverts.
- **Risques** : RS-07 (P2, dépendances transitives flottantes) et RP-05 (P2, builds non reproductibles) — précisément l'objet du lot ; risque d'introduction de changements de versions non liés si la mise à jour manque de discipline ; variant `HEIGHT_CHANNELS=on` déjà `BLOCKED` (VD-02).
- **Critères d'acceptation** : décision `Package.resolved` documentée et appliquée ; stratégie de mise à jour documentée ; résolutions transitives contrôlées et consignées dans `docs/validation.md` ; zéro changement de version hors périmètre ; registre (RP-05, RS-07, VD-11) mis à jour.
- **Tests et validations nécessaires** : `xcodegen generate` + compilation des deux variants (défaut et `HEIGHT_CHANNELS=on`) ; exécution des six suites de tests SPM ; consignation des versions effectivement liées (VD-11, Phase 6 étape 2) ; réexécution CI sur tout nouveau SHA. Aucune de ces validations n'est exécutable dans le sandbox actuel : tout reste `NOT_RUN`.

### LOT 2.5 — Tests du lecteur

**Statut (30 décembre 2026) : `IMPLEMENTED` (périmètre de l'approche 1) + `STATICALLY_REVIEWED` + `NOT_RUN`** — étude commitée `a4a6030` et implémentation commitée `806e649`, toutes deux poussées sur `origin/main` (`bf49d00`) ; preuves : `docs/audits/lot-2-5-etude-tests-lecteur.md`. **Arbitrage utilisateur : approche 1 validée.** L'implémentation corrige le constat initial sur `LiveTVViewportPrefetch` — une suite existait déjà (`LiveTVChannelUIWindowTests.swift:144`) — et ajoute **4 tests de cas limites** dans cette suite, sans modifier les tests existants. `VODPlaybackOptions`/`VODPlaybackPreferences`/`LivePlaybackPhase` ne nécessitent pas de test dédié justifié. **RP-09 reste ouverte** pour `makeLoadOptions()` ; l'approche 2 sera réévaluée après la Phase 6 et le rétablissement de l'accès CI. RP-24 documente les tests ajoutés, toujours `NOT_RUN`. Aucun test exécuté.

Priorité aux tests de :
- `makeLoadOptions()` ;
- configuration des traits et options ;
- transitions d'état ;
- erreurs de chargement ;
- changement de piste ;
- limites de seek ;
- politique de sélection de configuration.

---

## PHASE 3 — Convergence du Design System

**Priorité : P2 — Haute valeur UX**

### LOT 3.1 — Audit des tokens

**Statut (30 décembre 2026) : `IMPLEMENTED` (documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN`** — audit livré : `docs/audits/design-system-tokens-lot-3-1.md` (inventaire chiffré par catégorie, 18 constats D1–D18, architecture cible, 7 arbitrages A1–A7). Commit `badc8ec`, poussé sur `origin/main` (`bf49d00`). Aucun composant modifié, aucune compilation. Correction notable : les « 18 `Theme.font` » de l'audit initial sont en réalité des appels UIKit `GuideUIKitTheme.font` (D15) — recadrage du LOT 3.2 (A6).

**Arbitrages validés par l'utilisateur le 30 décembre 2026 :**
- **A1 = option 2** : supprimer uniquement les tokens dormants de `MediaTheme.swift` après vérification des usages, conserver les 5 tokens de focus actifs à valeur identique, ne pas modifier l'alias `MediaTheme`. En cas de doute : conserver le token et l'inscrire au registre pour la Phase 6. Exécuté dans le LOT 3.3.
- **A2 = option 2** : centraliser les valeurs actuelles de focus dans `EnglobedMetrics` avec des variantes nommées par rôle réel (cartes, boutons, commandes, Direct…), **strictement sans changement visuel** ; ne pas uniformiser artificiellement ; documenter les réserves 96/16 avant de les qualifier ; ne pas remplacer les implémentations custom par le focus natif dans ce lot. Exécuté dans le LOT 3.3.
- **A6 = option 1** : LOT 3.2 recadré sur la documentation de la frontière SwiftUI/UIKit et l'inventaire des tailles codées en dur, sans migration UIKit→SwiftUI et sans toucher aux ressources Inter. Définit le périmètre du LOT 3.2 ci-dessous.
- Restent en attente : A3 (live/error), A4 (autres tokens dormants), A5 (priorité de tokenisation des opacités). A7 acté : l'exception violet Direct est préservée.

Inventorier :
- couleurs ;
- typographies ;
- espacements ;
- tailles ;
- rayons ;
- élévations ;
- bordures ;
- animations ;
- opacités ;
- états de focus.

Pour chaque token : nom, valeur, usage, doublons et recommandation.

### LOT 3.2 — Typographie

**Statut (30 décembre 2026) : `IMPLEMENTED` (documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN`** — périmètre A6 exécuté : frontière documentée dans `design-system-foundation.md`, inventaire exhaustif livré dans `docs/audits/design-system-typography-lot-3-2.md`. Commit `47aeb1a`, poussé sur `origin/main` (`bf49d00`). **Aucun code Swift modifié** (aucune anomalie incontestable ; l'incohérence `LiveTV+Card.swift:209` est signalée au registre RP-15 sans correction, sa cible de rendu nécessitant une recette).

**Périmètre corrigé (arbitrage A6 validé le 30 décembre 2026) — exécuté :**
- **Objectif :** documenter la frontière typographique SwiftUI (`EnglobedDesign.font` : 317 appels, 8 rôles système Dynamic Type, `mono` 15, `icon` 32 — source déjà unique et cohérente) / UIKit (`GuideUIKitTheme.font` : 18 appels, `UIFontMetrics`, guide EPG) ; inventorier les tailles de police codées en dur hors tokens ; identifier les véritables exceptions et proposer leur traitement au cas par cas.
- **Exclusions :** aucune migration UIKit→SwiftUI ; aucune modification des ressources Inter (`TV/Fonts`, `UIAppFonts`) ; aucun renommage cosmétique ; ne pas refactoriser une architecture déjà cohérente pour uniformiser les noms.
- **Fichiers concernés (prévisionnel) :** `docs/design-system-foundation.md` (documentation) ; lecture seule de `EnglobedDesign+Typography.swift` et `GuideUIKitTheme.swift` ; inventaire des vues contenant des `.font(.system(size:))` en dur (fichier:ligne).
- **Critères d'acceptation :** frontière documentée ; inventaire des tailles en dur livrées ; exceptions listées avec traitement proposé ; aucun changement de rendu.
- **Dépendances :** LOT 3.1 (livré) ; indépendant du LOT 3.3 — exécuté après pour ne pas mélanger les chantiers (décision utilisateur).
- **Risques :** faible (documentaire + inventaire) ; toute retouche de code deviendrait un sous-lot séparé.
- **Vérification statique :** comptages lexicaux rejoués, `git diff --check`.
- **Validations `NOT_RUN` jusqu'en Phase 6 :** rendu Dynamic Type réel, lisibilité à distance, recette Apple TV.

**Résultats de l'inventaire (30 décembre 2026) :** 2 tailles en dur SwiftUI, toutes deux dans le contexte Direct borné (`LiveTV+CategoryMenu.swift:66` taille 27 ; `LiveTV+Card.swift:209` taille 20 — incohérence de namespace intra-ligne avec le token `.caption2` voisin, signalée RP-15 sans correction) ; 1 construction UIKit justifiée (sous-titres à taille dynamique, `SubtitleOverlayView.swift:207`) ; **zéro** `.font(.custom)`, **zéro** contournement de namespace SwiftUI, **zéro** `.font(.system(...))` sans taille. Recommandations R1–R5 dans l'audit (dont R2 : sous-lot ultérieur de tokenisation Direct avec recette visuelle Phase 6).

**Ancien périmètre (audit initial, caduc depuis D15/A6) :** « examiner les 18 appels `Theme.font` » reposait sur un comptage erroné — ces 18 appels sont UIKit (`GuideUIKitTheme.font`) ; il n'existe aucun `Theme.font` SwiftUI. Conservé pour l'historique, ne plus utiliser pour le pilotage.

Critère inchangé : une source de vérité typographique par contexte (SwiftUI / UIKit), avec exceptions documentées.

### LOT 3.3 — Focus tvOS

**Statut (30 décembre 2026) : `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN`** — centralisation exécutée statiquement (commit `47ef15c`, poussé sur `origin/main` `bf49d00`), valeurs strictement identiques, aucun consommateur modifié. Compilation et rendu : `NOT_RUN` jusqu'en Phase 6.

**Périmètre validé (arbitrages A1+A2 du 30 décembre 2026) :**
- **Objectif :** centraliser les valeurs actuelles de focus dans `EnglobedMetrics` avec des variantes nommées par rôle réel (`media`, `commande`, `rail`, `direct`), **valeurs strictement identiques** ; déléguer les tokens existants vers cette source unique **sans modifier les consommateurs** ; documenter les rôles des réserves 96 (marge de défilement de rail, `EpisodeRail.swift:27`) et 16 (padding local, `YouTubeSectionPicker.swift:34`) — D10 reclassé en différence fonctionnelle justifiée.
- **Volet A1 (validé) :** supprimer les 30 tokens dormants de `MediaTheme.swift` (vérification repo-wide : zéro référence sous les 3 patterns de qualification, aucune référence non-Swift) ; conserver les 5 tokens de focus actifs, délégués vers `EnglobedMetrics` à valeur identique ; alias `MediaTheme` inchangé.
- **Fichiers concernés :** `DesignSystem/EnglobedMetrics.swift` (ajout des variantes — source unique des littéraux), `DesignSystem/MediaTheme.swift` (délégation + suppression des dormants), `DesignSystem/Tokens/EnglobedDesign+Layout.swift` (délégation des tokens focus), `DesignSystem/MediaFocusStyle.swift` (remplacement des valeurs en dur : scales, opacité 0.32, durées 0.18/0.01), `LiveTVStyle.swift` (délégation des 6 métriques numériques de focus — couleurs inchangées, exception Direct préservée). **Aucun fichier consommateur modifié.**
- **Critères d'acceptation :** table de comparaison avant/après à valeurs strictement identiques ; aucun littéral de focus dupliqué hors `EnglobedMetrics.swift` ; `git diff --check` propre ; délimiteurs équilibrés ; aucun changement de rendu (par construction).
- **Risques de régression :** faible — délégations mécaniques `let`→`var` à valeur identique ; risque résiduel = erreur de recopie, mitigé par la table de comparaison et la revue du diff ; confirmation par compilation en Phase 6.
- **Stratégie de vérification statique :** grep repo-wide des valeurs et références avant/après chaque étape, revue du diff fichier par fichier, comptage des délimiteurs.
- **Exclusions :** pas de remplacement par le focus natif dans ce lot ; pas d'unification artificielle des scales/anneaux/ombres/réserves ; D12 (échelles de durées Motion vs `EnglobedDesign+Motion`) hors périmètre — tracée au registre (RP-14).
- **Validations `NOT_RUN` jusqu'en Phase 6 :** compilation, rendu du focus à la Siri Remote, animations et Reduce Motion, lisibilité à distance, recette Direct (exception violet).

**Suivi — implémentation du 30 décembre 2026 (commit `47ef15c`, poussé sur `origin/main` `bf49d00`) :**

Fichiers Swift modifiés (5, aucun consommateur) :
- `DesignSystem/EnglobedMetrics.swift` : ajout des variantes `media*` (10 valeurs), `command*` (4), `railFocusReserve` (1), `direct*` (6) — source unique des littéraux de focus ;
- `DesignSystem/MediaTheme.swift` : 30 tokens dormants supprimés (A1), 5 tokens focus conservés en délégation vers `metrics.media*` (A2) ; alias `MediaTheme` inchangé ;
- `DesignSystem/Tokens/EnglobedDesign+Layout.swift` : 6 tokens focus délégués (`focusReserve`→rail, `commandFocusScale`/`focusShadow*`→command, `cardFocusScale`→champ existant) ;
- `DesignSystem/MediaFocusStyle.swift` : valeurs en dur remplacées (scales 1.06/1.05, opacité 0.32, durées 0.18/0.01) par les références `metrics.media*` ;
- `LiveTVStyle.swift` : 6 métriques numériques de focus déléguées vers `metrics.direct*` ; couleurs et layout Direct inchangés.

Table de comparaison avant/après — **toutes valeurs strictement identiques** :

| Variante | Valeurs | Ancienne source | Nouvelle source |
|---|---|---|---|
| media | anneau 4/4, ombre 0.32/21/12, scales 1.06/1.05, réserve 16, durées 0.18/0.01 | `MediaTheme.swift` + dur dans `MediaFocusStyle` | `EnglobedMetrics.media*` |
| commande | scale 1.08, ombre 0.6/50/24 | `EnglobedDesign+Layout` | `EnglobedMetrics.command*` |
| rail | réserve 96 | `EnglobedDesign+Layout.focusReserve` | `EnglobedMetrics.railFocusReserve` |
| Direct | scale 1.03, pressé 0.98, ombre 0.40/30/18, bordure 3 | `LiveTVStyle.swift` | `EnglobedMetrics.direct*` |
| carte/bouton | scales 1.06/1.05, ombre 0.32/21/12, anneau 4.5/3 | `EnglobedMetrics` (déjà centralisé) | inchangé |

Vérifications statiques exécutées : zéro référence restante aux 30 tokens supprimés (repo-wide, 3 patterns + hors Swift) ; consommateurs des tokens conservés toujours résolus (`MediaFocusStyle`, `MediaTextFieldStyle.swift:21`, `YouTubeSectionPicker.swift:34`, `EpisodeRail.swift:27`, `RefonteCommandButtonBody.swift:23-25,68`, styles Direct) ; délimiteurs équilibrés sur les 5 fichiers ; `git diff --check` propre ; diff intégral relu. Seule valeur « 0.40 » restante hors `EnglobedMetrics` : l'opacité de la **couleur** `focusBackgroundStrong` (Direct), volontairement conservée dans `LiveTVStyle`.

Limites : revue lexicale et diff uniquement — **aucune compilation, aucun type-check, aucun rendu validé**. Confirmation par compilation et recette en Phase 6. D12 (échelles de durées Motion vs `EnglobedDesign+Motion`) reste ouverte (RP-14).

- inventorier `mediaFocus`, `focusLift` et styles natifs ;
- examiner les 5 usages `mediaFocus` et 2 `focusLift` signalés ;
- vérifier focus initial, déplacement, retour et focus après modal ;
- vérifier les états selected/focused/pressed/disabled ;
- préserver l'exception violette Live TV si elle est toujours pertinente ;
- tester les transitions et la lisibilité à distance.

Critère : système prévisible et homogène, exceptions explicites.

### LOT 3.4 — Boutons

**Statut (30 décembre 2026) : `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN`** — audit livré dans `docs/audits/design-system-buttons-lot-3-4.md` (commit `7b5e200`), sous-lots A8/A9 livrés dans le commit `83e8eb8`, tous poussés sur `origin/main` (`bf49d00`). L'audit initial était documentaire ; A8/A9 ont ensuite modifié du code Swift selon les arbitrages validés. **A10 reste reporté** à A5 + Phase 6. Action documentaire B3 : divergence documentation/code corrigée dans `design-system-components.md` §3. Compilation et rendu `NOT_RUN`.

**Constats principaux :** 7 ButtonStyle custom inventoriés avec consommateurs vérifiés repo-wide ; `MediaRowStyle` et `MediaMenuRowStyle` (+ alias `MusicSongMenuRowStyle`) **dormants** ; `RefonteCommandButtonStyle` mutualise déjà la plupart des boutons (36 fichiers) ; styles natifs : `.borderless`+`hoverEffect` (3 fichiers), `.bordered` (3), `.card` absent ; focus 100 % résolu via `EnglobedMetrics` (LOT 3.3) ; états pressés hétérogènes (0.72/0.8/0.85/scale 0.98) et désactivé géré par un seul style — recette Phase 6.

**Suivi — sous-lots exécutés le 30 décembre 2026 (commit `83e8eb8`, poussé sur `origin/main` `bf49d00`) :**
- **A8 (validé sous conditions) — `IMPLEMENTED` + `STATICALLY_REVIEWED`, compilation/rendu `NOT_RUN` :** suppression de `MediaRowStyle.swift`, `MediaMenuRowStyle.swift`, `MusicSongMenuRowStyle.swift`. Vérifications préalables concluantes : zéro consommateur Swift repo-wide, aucun alias/extension/metatype, types `internal` (aucune API inter-modules), zéro référence dans `Packages`, inclusion Xcode par dossier (`project.yml` sans edit). Post-vérification : zéro référence Swift restante ; `.mediaFocus` appelé uniquement par `MediaButtonStyle.swift:33`. Archives historiques `docs/refonte-*` volontairement inchangées (convention du dépôt). Résidu tracé au registre : case `.row` de `MediaFocusStyle.Kind` sans appelant, conservé par précaution. Impact rendu : nul par construction (code mort) ; confirmation compilation Phase 6.
- **A9 (validé sous conditions) — `IMPLEMENTED` + `STATICALLY_REVIEWED`, recette Direct `NOT_RUN` :** helpers partagés `LiveTVStyle.focusFill(reduceTransparency:)` et `LiveTVStyle.focusScaleValue(isPressed:focused:reduceMotion:)` ajoutés dans `LiveTVStyle.swift` ; `LiveTVChromeButtonStyle` (`LiveTV+Rows.swift`) et `LiveTVCardFocusStyle` (`LiveTV+Card.swift`) les consomment. Expressions strictement identiques aux implémentations retirées ; valeurs inchangées (`pressedScale`/`focusScale` délèguent toujours à `EnglobedMetrics.direct*`, LOT 3.3) ; couleurs et layout Direct séparés dans chaque style ; animations laissées aux call sites (pas de nouvelle dépendance `LiveTVStyle`→`Motion`). B5 (enum `Shape`) : **non mutualisé**, recommandation validée. A10 : **reporté** (déféré à A5 + Phase 6), aucun état visuel modifié.

- inventorier les sept ButtonStyles ;
- analyser les différences visuelles et fonctionnelles ;
- définir les variantes utiles ;
- partager l'implémentation lorsque pertinent ;
- préserver les comportements tvOS natifs ;
- vérifier tailles de cibles et focus.

### LOT 3.5 — Composants partagés

**Statut (30 décembre 2026) : `IMPLEMENTED` (audit documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN`** — audit livré : `docs/audits/design-system-components-lot-3-5.md` (commit `57c2e3d` pour l'audit initial, `58fa148` pour les décisions A11/A12/A13), tous deux poussés sur `origin/main` (`bf49d00`). **Aucun code Swift modifié.** Décisions utilisateur du 30/12/2026 : **A11/A12/A13 = mutualisations NON validées** — implémentations conservées, différences et consommateurs documentés, critères de décision et validations visuelles Phase 6 définis (addendum §7 de l'audit) ; C4–C6 documentaires, territoire Twitch et `ContentState.swift` non touchés.

**Constats principaux :** architecture **déjà largement mutualisée** — cartes univers qui **composent `MediaCard`** (YouTubeCard, TwitchCard, MusicSongCard ; 16 consommateurs), rows via `ListRow` (30), états plein écran via `EnglobedMessageStateView` (19, `YouTubeEmptyState` en wrapper), badges via `SourceBadge` (`WatchedBadge` wrapper), skeletons via `EnglobedSkeletonView` (17), en-têtes via `SectionHeader` (`SettingsSectionHeader` wrapper) et `HeroHeader` à métriques injectées. Duplications résiduelles : **C1** `MediaEmptyStateView` ≈ `EnglobedMessageStateView(.empty)` sans actions (1 consommateur) ; **C2** 3 vues d'erreur inline dont 2 wrappers `ListRow` quasi identiques ; **C3** 2 barres de progression aux contrats divergents (`RefonteProgressBar` 0…1/GeometryReader/12 consommateurs vs `PlaybackProgressBar` 0…100/scaleEffect/1 consommateur, opacités en dur liées à A5) ; **C4–C6** mineurs (pattern skeleton Twitch sensible, icônes d'état en dur 32/34, responsabilités de `ContentState.swift` → LOT 2.2).

Étudier notamment :
- `MediaCard` ;
- `PosterCard` ;
- `ChannelCard` ;
- `MusicCard` ;
- `SectionHeader` ;
- `ContentStateView` ;
- `LoadingSkeleton` ;
- `EmptyStateView` ;
- `ErrorStateView`.

Les noms sont des propositions, pas des exigences : réutiliser les conventions déjà présentes si elles sont meilleures.

### LOT 3.6 — Documentation du Design System

**Statut (30 décembre 2026) : `IMPLEMENTED` (documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN`** — rapport livré : `docs/audits/design-system-documentation-lot-3-6.md` (commit `58fa148`, poussé sur `origin/main` `bf49d00`). **Aucun code Swift modifié.** Corrections appliquées : références obsolètes de `recette-phase2.md` (styles supprimés A8, `.card`), `components.md` §7 (MediaTheme délégué, dormants supprimés, synthèse des sujets différés), nouvelle section 9 d'état courant dans `foundation.md` (instantanés DS-2 conservés comme historique), règle de centralisation du focus ajoutée à `design-regles.md`. **Bilan Phase 3** : lots 3.1–3.5 livrés et commités, documentation synchronisée avec le code ; restent à arbitrer A3/A4/A5, RP-14, RP-15, RP-22, Inter, résidu `.row` ; rendu `NOT_RUN` Phase 6 — la Phase 3 n'est pas déclarée validée visuellement.

- documenter les tokens ;
- documenter les composants et variantes ;
- ajouter des exemples ;
- préciser les règles de focus ;
- documenter les exceptions ;
- fournir des captures de référence si disponibles.

---

## PHASE 4 — Expérience utilisateur tvOS

**Priorité : P2 — Haute valeur produit**

### LOT 4.1 — Shell et navigation globale

- analyser la hiérarchie des sections ;
- réduire les ambiguïtés de navigation ;
- préserver le contexte de chaque univers ;
- contrôler le focus initial et le retour ;
- harmoniser les transitions ;
- examiner les états de chargement globaux ;
- éviter les interruptions visuelles lors des changements d'univers.

### LOT 4.2 — Accueil et découverte

- hiérarchie des sections ;
- lisibilité des titres ;
- équilibre entre visuels et métadonnées ;
- densité des carrousels ;
- cohérence des cartes ;
- états de chargement ;
- contenu vide ;
- actions contextuelles.

### LOT 4.3 — Fiches de contenu

- hiérarchie poster/hero ;
- titre, synopsis et métadonnées ;
- actions principales ;
- disponibilité des sources ;
- versions ;
- navigation vers lecture ;
- retour vers la position précédente ;
- focus et accessibilité.

### LOT 4.4 — Direct / IPTV

- hiérarchie guide/programme/chaîne ;
- lisibilité des horaires ;
- navigation horizontale et verticale ;
- accès favoris ;
- informations programme ;
- passage au lecteur ;
- gestion des chaînes indisponibles.

### LOT 4.5 — Lecteur vidéo

**Statut (31 décembre 2026) : `IMPLEMENTED` (documentaire — audit statique) + `STATICALLY_REVIEWED` + `NOT_RUN`** — audit livré : `docs/audits/lot-4-5-lecteur.md` (base `f81a61e`). **Aucun code Swift modifié.** Constats vérifiés fichier:ligne : architecture déjà découpée (§2.1), overlay à couches (§2.2), timeline/seek VOD + DVR + live (§2.3), contrôles (§2.4), menus audio/sous-titres (§2.5), focus et masquage 5 s fixe (§2.6) ; distinction commandes fréquentes/réglages avancés **déjà structurelle** (§2.7) ; vue d'informations techniques **déjà existante** (`StatsOverlay` + `YouTubePlayerInfoPanel`, §2.8) ; informations absentes déjà non affichées (§2.9). Cinq constats C1–C5 consignés (valeurs en dur hors tokens, opacités de piste territoire A5/RP-21, contrats de progression spécialisés, masquage 5 s non configurable + repli VoiceOver à recetter, `UnattendedPlays` statique global) avec quatre arbitrages A1–A4 **proposés, non exécutés** — toute correction = sous-lot séparé après arbitrage utilisateur et recette Phase 6.

- analyser l'overlay ;
- analyser timeline et seek ;
- analyser les contrôles ;
- analyser menus audio et sous-titres ;
- analyser focus et disparition des contrôles ;
- distinguer commandes fréquentes et réglages avancés ;
- proposer une vue d'informations techniques facultative ;
- n'afficher que les informations réellement disponibles.

### LOT 4.6 — Recherche

**Statut (31 décembre 2026) : `IMPLEMENTED` (corrections A1–A5, non commitées) + `STATICALLY_REVIEWED` + `NOT_RUN`** — base `1cd563d`, branche `vibe/lot-4-6-search-4960dd` ; audit initial à `41829ab` puis corrections documentées dans `docs/audits/lot-4-6-recherche.md`. **A1** : quatre fichiers morts supprimés après vérification repo-wide, trois tests réécrits sur `YouTubeDiscoveryClient.searchPage` et aide de dictée replacée dans le parcours réel. **A2/A5** : `SearchDebouncer` + jeton dans `EnglobeDCore`, tâches précédentes annulées et résultats obsolètes refusés ; délais 500/300/350 ms et seuils propres aux moteurs conservés. **A3** : `MusicView` migre vers `.searchable` avec focus natif ; shell/YouTube conservés et submit YouTube préservé. **A4** : erreurs et partiels IPTV/Twitch remontés sans écrasement, annulations Music/YouTube distinguées, contrats Stremio et modèles métier inchangés. Trois tests de debounce ajoutés ; tests Swift, compilation tvOS, CI et recette focus/VoiceOver `NOT_RUN`. Contrôles réellement passés : parité localisation 364 clés/15 catalogues, JSON, `git diff --check` et revues lexicales. RP-28 reste ouvert jusqu’aux preuves d’exécution Phase 6.

- inventorier les moteurs de recherche existants ;
- définir les besoins d'une recherche transversale ;
- proposer une architecture sans couplage artificiel ;
- définir regroupement et tri des résultats ;
- vérifier clavier tvOS, focus et annulation ;
- traiter historique et suggestions uniquement si utiles.

### LOT 4.7 — YouTube Music

- cohérence de navigation ;
- lisibilité des cartes ;
- recherche ;
- file d'attente ;
- écran de lecture ;
- continuité audio ;
- cohérence des contrôles.

**Statut initial (1er janvier 2027, avant les intégrations B3) :** LOT 4.7-1 `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` (commit `176e6cbe36e2281f8e2150582fce1f0c166a7a37` sur `main`, audit post-push `PASS_WITH_RESERVATIONS`) ; LOT 4.7-1-R documentaire **non commité** (working tree préservé) ; LOT 4.7-2 = audit produit/UX/architecture en lecture seule + décisions produit validées + présent découpage ; **LOT 4.7-2-A-R** = correction du finding NP-01 (voir v2.0 en section 8). **Aucune validation d'exécution (CI, suites, recette Apple TV) sur `176e6cb`** — réserves explicites maintenues, regroupées en Phase 6. Décisions produit du 1er janv. 2027 : mini-player à **insertion par surface** (écran principal via `MainViewContent.safeAreaInset` ; surfaces `fullScreenCover` via `.musicMiniPlayerOverlay` — finding NP-01 initial « double insertion » invalide, corrigé par le LOT 4.7-2-A-R) ; pas de reprise audio automatique après relance (persistance conservée) ; branches Music de `PlayerScreen` conservées en **legacy défensif** ; vitesse/sleep timer via Options uniquement. Détail : [Roadmap YouTube / Music](youtube-roadmap-status.md), section « LOT 4.7 — 1er janvier 2027 ».

**État courant post LOT 4.7-2-E :** `main` et `origin/main` sont à `106be989cde2fc77752bda104c6152f87b791ac5`. Les correctifs B3-1/B3-3 et le cleanup B3-2 y sont intégrés ; ce dernier retire les choosers directs et `MusicSleepTimerLabel.swift`, conserve Options comme chemin actif et ajoute le catch `MusicError.cancelled`. L’ancien ensemble de vues Now Playing supprimé en R11 (`2f973254c6b7154953d8e536062b8f0e6127db27`), les branches Legacy défensives `PlayerScreen`/`PlayerView` et les composants d’état orphelins conservés sont trois catégories distinctes. Revue statique seulement : tests, suites et build `NOT_RUN`, aucun run CI démontré sur `106be98`, recette Apple TV `NOT_RUN`, focus et scroll des paroles `NOT_VERIFIED` ; aucun défaut runtime affirmé sans reproduction.

#### LOT 4.7-2-A — Mini-player : cartographie et non-régression (reformulé par le LOT 4.7-2-A-R, en attente d'autorisation explicite)

- **Périmètre :** documenter les points d'insertion du mini-player (écran principal : `MainViewContent.safeAreaInset`, `MainViewContent.swift:124-135` ; surfaces `fullScreenCover` Versions / Player vidéo / Collection YouTube : `.musicMiniPlayerOverlay`, `PlayFlow.swift:161, 210, 215`, chacun dans la closure de son cover) ; documenter les règles de visibilité (`YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer` : session active et plein écran absent) ; documenter la responsabilité du focus local (`@FocusState` du modifier pour le bouton d'ouverture ; binding `miniPlayerFocused` sur l'écran principal) ; vérifier les tests existants ; proposer des tests de non-régression si une couverture automatisable existe ; définir une recette Apple TV pour les trois surfaces plein écran. **Aucune suppression ou fusion des mécanismes existants** — le finding NP-01 initial (« double insertion structurelle », P1) est **invalide** (erreur d'audit corrigée) : il n'existe pas de preuve de double apparition simultanée, le contenu sous-jacent étant masqué pendant un `fullScreenCover`.
- **Fichiers potentiellement concernés :** documentation dans un premier temps ; le cas échéant `TV/Sources/MainViewContent.swift`, `TV/Sources/PlayFlow.swift`, `TV/Sources/MusicMiniPlayerOverlay.swift`, `TV/Sources/MusicMiniPlayerView.swift`, `TV/Sources/MusicMiniPlayerFocus.swift` (commentaires de clarification uniquement, sur arbitrage explicite).
- **Tests identifiés :** `YouTubeMusicPlaybackSessionPolicyTests.swift` (visibilité et restauration de focus du mini-player, existant — `NOT_RUN` à ce jour) ; preuve repo-wide des points d'insertion (grep `MusicMiniPlayerView` / `musicMiniPlayerOverlay` : 2 instanciations, 3 appels, tous dans des closures de covers) ; tests de non-régression à proposer si une couverture automatisable existe ; recette Apple TV des trois surfaces plein écran.
- **Critères d'acceptation :** cartographie documentée et relue ; visibilité et focus inchangés ; aucun mécanisme supprimé ou fusionné ; compilation + six suites + recette device des trois covers.
- **Stratégie de retour arrière :** statu quo documenté = aucun changement de code ; toute évolution ultérieure = commit dédié réversible (branche dédiée + PR).
- **Risques :** **faible** en l'état (aucun changement de code) ; tout retrait du modifier constituerait une **régression fonctionnelle démontrée** (perte du mini-player et de son focus local sur les covers Versions, Player vidéo, Collection YouTube). Comportement réel sur Apple TV : `NOT_VERIFIED`.

#### LOT 4.7-2-B — Now Playing

- **Périmètre :** confrontation de l'inventaire LOT 4.7-2 aux composants existants ; nettoyage du code mort **démontré** uniquement (vues sans consommateurs : `MusicNowPlayingStateView`, vue `MusicSleepTimerLabel`) ; **conservation des fonctionnalités** — la décision initiale de ne pas supprimer les closures vitesse/sleep timer sur seule apparence d'inutilisation est historisée ; leur retrait et celui des choosers directs sont intégrés dans `106be989cde2fc77752bda104c6152f87b791ac5`, tandis que les commandes Options (shuffle, repeat, vitesse, sleep timer) restent le chemin actif, avec accessibilité et fonctionnement réels à prouver en recette.
- **Fichiers potentiellement concernés :** `TV/Sources/MusicNowPlaying*.swift`, `TV/Sources/MusicRoadmap*.swift`, `TV/Sources/MusicSleepTimerLabel.swift`, `TV/Sources/MusicPlaybackProgressView.swift`.
- **Tests identifiés :** vérification repo-wide des consommateurs avant toute suppression ; suite YouTubeMusicKit ; recette device (focus, Options, paroles, états loading/erreur).
- **Critères d'acceptation :** zéro régression fonctionnelle ; Options accessibles et fonctionnelles (preuve device) ; suppressions limitées au code mort prouvé (0 consommateur re-vérifié) ; compilation + suites + recette.
- **Stratégie de retour arrière :** revert du commit ; suppressions de code mort réversibles par nature.
- **Risques :** **faible à moyen** — risque principal = supprimer une fonctionnalité encore atteinte par un chemin non inventorié ; mitigé par la règle « preuve de non-utilisation repo-wide » et la recette device.

#### LOT 4.7-2-B3-3 — Lyrics Lifecycle (1er janvier 2027)

**Statut : `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN`** — correction durable du cycle de vie des paroles après audit exhaustif (preuves fichier:ligne). Aucun test exécuté (toolchain absente) ; recette Apple TV requise.

- **Problèmes démontrés** : (F1) la tâche de chargement des paroles était lancée sans être stockée (`PlayerView+Skip.swift:39`) — les annulations d'`extrasTask` (`PlayerView+Lifecycle.swift:234,273`) ne se propagent pas à une tâche enfant indépendante : tâche orpheline après `stop()`, rétention du model, publication dans un model abandonné ; `loadExtras` ne vérifiait pas `Task.isCancelled` avant le lancement. (F2) aucun signal de fin de chargement dans le model → gap B3-2 (état « No lyrics available » inaccessible à la réouverture de Now Playing après un chargement terminé vide, démontré statiquement en B3-2). (F3) garde de publication `!Task.isCancelled` vacuous (rien n'annulait cette tâche) et absence de protection contre les réponses hors ordre sur un même model.
- **Correction retenue** : tâche suivie (`lyricsTask`, annulée avant relance dans `loadExtras` et dans `start()`/`stop()`) ; ticket de génération réutilisant `YouTubeMusicQueueGeneration` (type public déjà testé) — garde de publication `accepts(ticket:isCancelled:)` et `defer` conditionné au ticket courant (une tâche remplacée ne publie plus et ne marque pas la fin de chargement) ; signal model `lyricsLoadFinished` ; gardes `!Task.isCancelled` au lancement (`loadExtras`) et en entrée (`loadLyrics`). Le workaround vue de B3-1 (`@State lyricsLoadCompleted` + `onChange`) est remplacé par le signal model dans `MusicNowPlayingContentView.showsLyrics` — le gap B3-2 est clos durablement.
- **Fichiers modifiés** : `TV/Sources/PlayerView.swift`, `TV/Sources/PlayerView+Skip.swift`, `TV/Sources/PlayerView+Lifecycle.swift`, `TV/Sources/MusicNowPlayingContentView.swift`. Pipeline audio, engine, transport, queue, navigation : inchangés. `PlayerView+Live.swift` volontairement non modifié (musique jamais live — `loadExtras` garde `!isLive`).
- **Tests** : sémantique de génération déjà couverte par `YouTubeMusicQueueGenerationTests` ; pas de target de test TV dans `project.yml` → câblage `loadLyrics` non automatisable en l'état ; **NOT_RUN**. Recette Apple TV requise : chargement, annulation, changements rapides de morceaux, réouverture Now Playing après chargement vide (gap B3-2), synchronisation inchangée.
- **Risques résiduels** : compilation non vérifiée (revue statique) ; interprétation « erreur de chargement → état vide » inchangée depuis B3-1 (à confirmer produit) ; activation du réglage Paroles en cours de session figée par `let musicLyricsEnabled` (préexistant).

#### LOT 4.7-2-C — File d'attente

- **Périmètre :** cohérence Now Playing ↔ Queue (ouverture, retour, origine de focus via `MusicQueueNavigation`) ; shuffle et ordre original (`originalQueueIDs` sur tous les chemins, y compris replay) ; Next / Previous / Repeat ; préservation du focus après mutation (move / remove / clear).
- **Fichiers potentiellement concernés :** `TV/Sources/MusicQueue*.swift`, `TV/Sources/MusicPlaybackSession*.swift`, `TV/Sources/MusicNowPlayingTransportView.swift`, policies de `Packages/YouTubeMusicKit`.
- **Tests identifiés :** suite YouTubeMusicKit (policies de file, dont les 4 tests ajoutés par LOT 4.7-1) ; recette device des mutations et du focus.
- **Critères d'acceptation :** ordre original restauré exactement (toggle shuffle OFF) ; replay sans double shuffle ; focus préservé après chaque mutation ; compilation + suites + recette.
- **Stratégie de retour arrière :** revert du commit ; les policies pures sont testables unitairement.
- **Risques :** **moyen** — synchronisation runtime (`PlayRequest`) ↔ persisté (`center.musicQueue`) avec garde `ignoreMismatchedSession` ; risque de désynchronisation silencieuse à couvrir par la recette.

#### LOT 4.7-2-D — Legacy

- **Périmètre :** cartographie des protections restantes dans `PlayerScreen`/`PlayerView` (branches `isMusicPlayback` : garde shuffle `PlayerScreen+Lifecycle.swift:34-56`, persistance de la file, background audio `PlayerScreen.swift:182`, skip, `audioOnly` `PlayerView+Load.swift:49`) ; justification documentée de chaque branche conservée comme **legacy défensif** ; **aucun retrait avant preuve de non-régression** (routage actuel : `PlayFlow.swift:186-201` n'envoie aucune requête music vers `PlayerScreen`).
- **Fichiers potentiellement concernés :** `TV/Sources/PlayerScreen*.swift`, `TV/Sources/PlayerView*.swift`, `TV/Sources/PlayFlow.swift`.
- **Tests identifiés :** inventaire repo-wide des chemins atteignant `PlayerScreen` avec une requête music ; recette des chemins vidéo (non-régression) ; compilation + suites.
- **Critères d'acceptation :** cartographie documentée et relue ; en l'état, **statu quo documenté** ; tout retrait ultérieur ne se décide que sur preuve (chemin mort démontré + recette vidéo et music).
- **Stratégie de retour arrière :** statu quo = aucun changement de code ; tout retrait futur = commit dédié réversible.
- **Risques :** **faible en statu quo** ; moyen en cas de retrait précipité (gardes de défense en profondeur volontairement conservées par LOT 4.7-1).

### LOT 4.8 — Accessibilité et confort

**Statut (31 décembre 2026) : `IN_PROGRESS` + `STATICALLY_REVIEWED` + `NOT_RUN`** — corrections ciblées F1 à F4 écrites sur `vibe/lot-4-8-accessibility-35bf2b` depuis `027b985` : parents accessibles pour les chargements listés, annonce EPG y compris dans le label parent des cartes Direct, pourcentage dans la valeur de `PrimaryPlayButton` avec override Stremio conservé, et suppression de la double annonce du temps restant dans `LivePlaybackBar`. Quatre tests Swift Testing des formateurs d’accessibilité sont ajoutés mais non exécutés ; build tvOS et recette VoiceOver `NOT_RUN`. Statut global : `IMPLEMENTATION_PARTIAL`. Détails et commandes : `docs/audits/lot-4-8-accessibilite.md` et `docs/validation.md`. Les skeletons silencieux hors liste initiale nécessitent un arbitrage séparé.

- contraste ;
- lisibilité à distance ;
- tailles de texte ;
- VoiceOver ;
- Reduce Motion ;
- indications de focus ;
- clarté des messages ;
- zones d'interaction ;
- prévention des actions destructives accidentelles.

---

## PHASE 5 — Performance, observabilité et évolutions

**Priorité : P3 — Évolution**

### LOT 5.1 — Optimisations SwiftUI

- mesurer les recalculs ;
- analyser les dépendances d'état ;
- mesurer chargement d'images ;
- contrôler la mémoire des carrousels ;
- contrôler les tâches de fond ;
- analyser les transitions ;
- mesurer les temps de navigation.

Ne pas optimiser sur intuition seule : établir des mesures avant/après.

### LOT 5.2 — Évolutions AetherEngine facultatives

Évaluer individuellement :
- `PictureInPictureSession` ;
- `upscaleYieldsToAtmos` ;
- `setLineArt(_:)` ;
- `switchesAudioInPlace`.

Pour chaque API :
- vérifier documentation et signature de la version ;
- décrire le bénéfice utilisateur ;
- analyser le code existant ;
- évaluer risques et compatibilité ;
- proposer un prototype isolé ;
- tester sur matériel approprié ;
- ne généraliser qu'après preuve.

### LOT 5.3 — Observabilité

- logs structurés ;
- erreurs de lecture ;
- erreurs réseau ;
- temps de chargement ;
- diagnostic focus/navigation ;
- version moteur et configuration ;
- redaction stricte des secrets et données personnelles.

### LOT 5.4 — Tests et non-régression

- tests unitaires ciblés ;
- tests d'intégration ;
- tests de navigation lorsque l'infrastructure le permet ;
- tests de configuration lecteur ;
- tests de parsing et de flux ;
- jeux de données représentatifs ;
- checklists de recette physique.

---

## PHASE 6 — Stabilisation globale (v1.1)

**Priorité : P0 — Condition de toute livraison**<br>
**Statut : `NOT_STARTED`** — planifiée.

**Condition d'entrée :** les lots de développement des phases 1 à 5 sont `IMPLEMENTED` (ou arbitrés comme abandonnés), et le registre `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` a été revu.

**Contenu :** cette phase absorbe les LOT 0.2 et 0.4 ainsi que toutes les validations reportées des phases 1 à 5.

1. **Vérification de l'environnement Xcode** : macOS, Xcode 27+, SDK tvOS 26.6, XcodeGen, simulateurs (commandes : `docs/validation/LOT-0.1-PREPARATION.md` §7.1).
2. **Résolution des dépendances** : pins AetherEngine 7.87.0, dépendances transitives ; arbitrage `Package.resolved` (LOT 2.4).
3. **Compilation de toutes les variantes** : variant AetherEngine par défaut et `HEIGHT_CHANNELS=on`, app + Top Shelf.
4. **Exécution des six suites de tests** + parité de localisation.
5. **Correction des erreurs de compilation**, par lots réversibles.
6. **Correction des tests en échec** — aucun test désactivé pour faire passer la campagne.
7. **Analyse des régressions** : comparaison aux comportements documentés dans `docs/validation.md`.
8. **Tests fonctionnels** : lots 1.1 à 1.6.
9. **Recette complète Apple TV** : LOT 0.4 + checklists UX/UI (§9 de `LOT-0.1-PREPARATION.md`).
10. **Vérification UX/UI** : focus Siri Remote, lisibilité à distance, accessibilité, captures avant/après.
11. **Génération et vérification de l'application finale** : IPA, versioning, secrets injectés hors dépôt.

**Règle de sortie :** aucun déploiement final n'est autorisé tant que les problèmes critiques (P0/P1 du registre des risques) ne sont pas résolus. Chaque correction de la Phase 6 est consignée dans `docs/validation.md` (SHA, commandes, résultats).

---

# 5. Dépendances et ordre recommandé (v1.1)

Depuis la stratégie de validation différée, **aucun lot de développement ne dépend de la baseline de compilation** (reportée en Phase 6). L'ordre ci-dessous privilégie les lots réalisables sans Xcode et évite les refactorings prématurés : les lots déjà documentés comme implémentés statiquement dans `docs/validation.md` ne sont pas rouverts.

| Ordre | Lot | Dépendance principale / remarque |
|---:|---|---|
| 1 | 3.1 Tokens | **Livré et poussé sur `main`** (`badc8ec`) ; A1/A2/A6 exécutés, A3/A4/A5 ouverts, A7 acté |
| 2 | 2.5 Tests lecteur | **Approche 1 livrée et poussée** (`a4a6030`, `806e649`) ; RP-09 ouverte ; tests `NOT_RUN` |
| 3 | 2.2 Refactoring fichiers volumineux | **6/6 traités et poussés** (`150ffc2`, `82cc63b`, `8035f8b`, `bf49d00`) ; compilation Phase 6 |
| 4 | 3.3 Focus tvOS | **Livré et poussé** (`47ef15c`) ; valeurs strictement identiques ; compilation/rendu `NOT_RUN` |
| 5 | 3.2 Typographie (périmètre A6 recadré) | **Livré et poussé** (`47aeb1a`) ; inventaire et frontière documentés ; rendu `NOT_RUN` |
| 6 | 3.4 Boutons, 3.5 Composants, 2.3 États UI | 3.4 poussé (`7b5e200`, `83e8eb8`), 3.5 poussé (`57c2e3d`, `58fa148`) ; **2.3 = prochain lot recommandé** ; A11/A12/A13 conservées et convergence partielle documentée — ne pas rouvrir |
| 7 | 2.4 Dépendances | **Arbitrage « versionner » rendu (31/12/2026)** ; injection script implémentée statiquement ; génération du fichier racine sur Mac puis résolution effective en Phase 6 |
| 8 | 2.1 Convergence YouTube | **Déjà `IMPLEMENTED` statiquement** (docs/validation.md) — ne pas rouvrir ; parité et suppression d'anciens chemins arbitrées en Phase 6 |
| 9 | 4.1 à 4.8 UX/UI | 3.x stabilisé statiquement ; lots 4.1–4.4 et 4.7 déjà partiellement documentés — poursuivre sans rouvrir |
| 10 | 1.1 à 1.6 Fiabilisation | Corrections statiques en continu ; recettes en Phase 6 |
| 11 | 5.2 Évolutions AetherEngine | Prototypes isolés ; tests matériel en Phase 6 |
| 12 | 5.1 Optimisations, 5.3 Observabilité, 5.4 Non-régression | 5.1 exige des mesures : reporté Phase 6 ; 5.3/5.4 préparables statiquement |
| 13 | **6 Stabilisation globale** | Tous les lots de dev `IMPLEMENTED` + registre revu |

**LOT 0.3 (CI/CD)** : `BLOCKED` (accès CI indisponible, décision utilisateur du 30 déc. 2026) — à réévaluer ultérieurement ; ne bloque aucun développement et aucun workflow n'est modifié.

---

# 6. Définition de terminé (DoD)

**Mode v1.1 (validation différée) :** pendant les phases 1 à 5, un lot plafonne à `IMPLEMENTED` / `STATICALLY_REVIEWED` avec `NOT_RUN` ; il ne peut atteindre `PASSED` qu'en Phase 6, sur preuves d'exécution consignées. La présente DoD s'applique pleinement à la Phase 6.

Un lot est considéré comme validé uniquement si :

- le périmètre est respecté ;
- les fichiers modifiés sont listés ;
- les choix techniques sont expliqués ;
- les tests pertinents ont été exécutés ;
- la compilation est réussie lorsque possible ;
- les tests non exécutés sont explicitement listés ;
- aucune régression connue n'est masquée ;
- les captures ou recettes nécessaires sont jointes ou référencées ;
- la documentation est mise à jour ;
- les limitations sont clairement indiquées ;
- les changements sont relus ;
- l'utilisateur a validé le lot lorsque le changement est majeur.

## 7. Journal de suivi

**Avertissement commun :** sauf mention `PASSED`, aucun statut ci-dessous ne vaut compilation, test exécuté ni recette sur le HEAD de code de référence (`bf49d00`, poussé sur `origin/main` le 30 décembre 2026 ; les commits documentaires ultérieurs ne modifient pas ce périmètre de validation). Les mentions « documenté » renvoient à `docs/validation.md`, qui consigne des travaux réalisées statiquement sans compilation. Statuts au 30 décembre 2026 (v1.1).

| Lot | Statut | Référence / preuves | Notes |
|---|---|---|---|
| 0.1 | `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` | Commits `c8fb55c`, `5dff32e` (main) ; `docs/validation/LOT-0.1-*.md` | Préparation documentaire réalisée ; contrôles statiques exécutés ; validations Xcode `NOT_RUN` — aucune validation technique de l'application réussie |
| 0.2 | `BLOCKED` | Commandes : `LOT-0.1-PREPARATION.md` §7 | Reporté Phase 6 (pas de macOS/Xcode) |
| 0.3 | `BLOCKED` | Constats : `codemagic.yaml` (4/6 suites), `build-ipa.yml` (manuel) | Accès CI indisponible (décision utilisateur 30 déc. 2026) : ne pas modifier les workflows ; à réévaluer ultérieurement, **non bloquant** |
| 0.4 | `BLOCKED` | Checklist : `LOT-0.1-PREPARATION.md` §9 | Reporté Phase 6 |
| 1.1 | `NOT_RUN` | Corrections Stremio 2C documentées (validation.md) | Recette reportée Phase 6 |
| 1.2 | `NOT_RUN` | Refonte Direct documentée (commits `fix(direct)` sur main) | Recette reportée Phase 6 |
| 1.3 | `NOT_RUN` | Voir 2.1 | Recette reportée Phase 6 |
| 1.4 | `NOT_RUN` | — | Recette reportée Phase 6 |
| 1.5 | `NOT_RUN` | R9 mergée (PR #82), non compilée sur le HEAD courant | Recette reportée Phase 6 |
| 1.6 | `NOT_STARTED` | — | Corrections statiques possibles en continu |
| 2.1 | `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` | Convergence YouTube documentée (validation.md, 29 déc.) | Gate de sortie non levé ; ne pas rouvrir ; arbitrage final en Phase 6 |
| 2.2 | `IMPLEMENTED` (statique) + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/lot-2-2-refactoring-fichiers-volumineux.md` ; commits `150ffc2`, `82cc63b`, `8035f8b`, `bf49d00` poussés sur `main` | 6/6 traités : 5 découpes avec preuves d'intégrité + 1 statu quo documenté (`YouTubeResolver`, option B validée) ; résiduel `ContentState.swift` (RP-22) ; compilation Phase 6 |
| 2.3 | `IMPLEMENTED` (statique/documentaire) + `NOT_RUN` | Découpage C1–C4 documenté (section LOT 2.3) ; commits C1 `5fa3b5c`, `6e4593e`, C2 `7690411` ; preuve CI dans `docs/validation.md` | Développement clos le 31/12/2026 (4/4 sous-lots traités) : exécutions CI partielles réussies au `7690411` (compilation par défaut C1/C2, 7/7 tests C1) ; recette Apple TV `NOT_RUN` ; C3 livré (documentaire `IMPLEMENTED` + `STATICALLY_REVIEWED`, recette `NOT_RUN` — `docs/audits/lot-2-3-c3-matrice-accessibilite.md`, branche `vibe/lot-2-3-c3-ee7a97`) ; **C4 `CLOSED_AS_IS`** (statu quo documenté, décision utilisateur 31/12/2026 — `ContentState.swift` conservé, aucun changement Swift) ; validation matérielle et gate Phase 6 toujours `NOT_RUN` ; variant Heights et futurs SHA à revalider |
| 2.4 | `IMPLEMENTED` (statique) + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/lot-2-4-dependances.md` ; branche `vibe/lot-2-4-e8e10b` (non commité) | Arbitrage « versionner » (Option A, 31/12/2026) ; injection `Package.resolved` racine dans `make-ipa.sh` ; fichier racine à générer sur Mac ; aucune version modifiée ; RP-05/RS-07 ouverts, VD-11 Phase 6 |
| 2.5 | `IMPLEMENTED` (approche 1) + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/lot-2-5-etude-tests-lecteur.md` ; commits `a4a6030` et `806e649` poussés sur `main` | Correctif RP-24 + 4 tests de cas limites `LiveTVViewportPrefetch` ; **RP-09 reste ouverte** pour `makeLoadOptions()` ; approche 2 réévaluée après Phase 6 + accès CI ; tests `NOT_RUN` |
| 3.1 | `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/design-system-tokens-lot-3-1.md` ; commit `badc8ec` poussé sur `main` | Audit validé sur le plan documentaire ; A1/A2/A6 exécutés, A3/A4/A5 en attente, A7 acté |
| 3.2 | `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/design-system-typography-lot-3-2.md` + `design-system-foundation.md` ; commit `47aeb1a` poussé sur `main` | Frontière SwiftUI/UIKit/sous-titres documentée ; inventaire : 2 tailles en dur Direct (RP-15 signalée), 1 UIKit justifiée, zéro contournement SwiftUI ; aucun code modifié ; rendu `NOT_RUN` → Phase 6 |
| 3.3 | `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` | Commit `47ef15c` poussé sur `main` ; suivi détaillé dans la section LOT 3.3 | 5 fichiers Swift modifiés, aucun consommateur ; valeurs avant/après strictement identiques ; 30 dormants `MediaTheme` supprimés (A1) ; compilation et rendu `NOT_RUN` → Phase 6 |
| 3.4 | `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/design-system-buttons-lot-3-4.md` ; commits `7b5e200` (audit) et `83e8eb8` (A8/A9) poussés sur `main` | Audit 7 styles + correction divergence doc (B3) ; A8 exécuté (3 fichiers dormants supprimés, zéro référence) ; A9 exécuté (socle focus Direct mutualisé à comportements identiques) ; A10 reporté à A5 ; B5 non mutualisé ; compilation/rendu `NOT_RUN` → Phase 6 |
| 3.5 | `IMPLEMENTED` (audit) + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/design-system-components-lot-3-5.md` ; commits `57c2e3d` (audit) et `58fa148` (décisions A11/A12/A13) poussés sur `main` | Mutualisation existante confirmée ; C1/C2/C3 documentés avec critères de décision + validations Phase 6 (addendum §7) ; **A11/A12/A13 non validées : implémentations conservées** ; C4–C6 documentaires (RP-19 à RP-22) ; aucun code modifié |
| 3.6 | `IMPLEMENTED` (documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/design-system-documentation-lot-3-6.md` ; commit `58fa148` poussé sur `main` | Références obsolètes corrigées (recette-phase2, components §7) ; état courant documenté (foundation §9) ; règle focus centralisée (design-regles) ; bilan Phase 3 : reste A3/A4/A5, RP-14/15/22, Inter, résidu `.row` ; captures de référence Phase 6 |
| 4.1 | `IN_PROGRESS` | Phase 2A documentée (validation.md) | Non compilée sur le HEAD courant |
| 4.2 | `IN_PROGRESS` | R13 + retrait du header documentés | Recette Phase 6 |
| 4.3 | `IN_PROGRESS` | Passes « Air avant densité » + R13 documentées | Recette Phase 6 |
| 4.4 | `IN_PROGRESS` | Refonte Direct documentée (`design-regles.md` aligné) | Recette Phase 6 |
| 4.5 | `IMPLEMENTED` (documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/lot-4-5-lecteur.md` (31/12/2026, base `f81a61e`) | Audit statique du lecteur livré, aucun code modifié ; constats C1–C5 + arbitrages A1–A4 proposés (non exécutés) ; infos techniques déjà existantes (`StatsOverlay`, panneau YouTube Info) ; compilation/recette `NOT_RUN` → Phase 6 |
| 4.6 | `IMPLEMENTED` (A1–A5, non commité) + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/lot-4-6-recherche.md` ; branche `vibe/lot-4-6-search-4960dd`, base `1cd563d` | Code mort supprimé, debounce/jeton mutualisé, `.searchable` Music, erreurs IPTV/Twitch et annulations corrigées ; 3 tests debounce ajoutés + 3 tests YouTube réécrits ; localisation 364/15 et contrôles statiques passés ; compilation, six suites, CI et recette `NOT_RUN` → Phase 6 ; RP-28 ouvert |
| 4.7 | `IN_PROGRESS` — 4.7-1 `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` ; 4.7-2 audit + décisions documentées ; NP-01 corrigé (4.7-2-A-R) ; B3-3 lyrics lifecycle et B3-2 cleanup `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` | Commit `176e6cb` pour 4.7-1 ; HEAD `main` `106be989cde2fc77752bda104c6152f87b791ac5` pour la séquence B3 ; audit 4.7-1 `PASS_WITH_RESERVATIONS` ; consolidation E `PASS_WITH_LIMITATIONS` | Correctifs B3 intégrés sur `main` ; choosers directs et `MusicSleepTimerLabel.swift` retirés, Options chemin actif, catch `MusicError.cancelled` présent ; tests et build `NOT_RUN`, aucun run CI démontré sur `106be98`, recette Apple TV `NOT_RUN` ; focus et scroll des paroles `NOT_VERIFIED` ; gap B3-2 clos statiquement par B3-3 (signal model `lyricsLoadFinished`) |
| 4.8 | `IN_PROGRESS` + `STATICALLY_REVIEWED` + `NOT_RUN` | `docs/audits/lot-4-8-accessibilite.md` ; branche `vibe/lot-4-8-accessibility-35bf2b` depuis `027b985` | Corrections F1 à F4 et quatre tests ajoutés ; tests Swift, build tvOS et recette VoiceOver `NOT_RUN` ; `IMPLEMENTATION_PARTIAL` ; validations à associer au SHA intégré ; skeletons hors liste à arbitrer |
| 5.1 | `NOT_STARTED` | Aucune mesure documentée | Exige des mesures : Phase 6 |
| 5.2 | `NOT_STARTED` | Inventaire LOT 0.1 : 4 API présentes en 7.87.0, aucune utilisée | Prototypes isolés possibles |
| 5.3 | `NOT_STARTED` | `AppLog` avec redaction existe | Logs structurés à définir |
| 5.4 | `IN_PROGRESS` | 141 fichiers de tests inventoriés (LOT 0.1) | Jamais exécutés sur le HEAD courant |
| 6 | `NOT_STARTED` | § PHASE 6 ci-dessus | Absorbe 0.2, 0.4 et toutes les validations reportées |

---

## 8. Rappel de périmètre

Cette roadmap est une proposition construite à partir d'un audit statique. Les constats, chemins, métriques, versions et noms de symboles doivent être revalidés dans le dépôt avant implémentation. En cas de divergence, le code et l'état Git actuels font foi.

**Priorité immédiate (v1.3, 31 décembre 2026) : `origin/main` est à `fdd6958` (contient les LOT 2.2, 2.5, 3.1 à 3.6, le correctif LOT 4.8 et la clôture documentaire du LOT 2.3). LOT 2.3 clos côté développement (4/4 sous-lots traités ; C4 `CLOSED_AS_IS` par statu quo documenté) — validations matérielles toujours `NOT_RUN` (Phase 6). **LOT 2.4 (Reproductibilité des dépendances) lancé le 31/12/2026 après arbitrage utilisateur « versionner `Package.resolved` » (Option A)** : audit et stratégie livrés (`docs/audits/lot-2-4-dependances.md`), injection du fichier racine dans `scripts/make-ipa.sh` implémentée statiquement sur la branche `vibe/lot-2-4-e8e10b` (non commité) ; **action restante : génération initiale du `Package.resolved` racine sur Mac**, puis commit, run Bitrise et consignation VD-11 en Phase 6 ; aucune version de dépendance modifiée. Restent ouverts A3/A4/A5, RP-14, RP-15, RP-22 (volets C4 Twitch et C5 icônes), RP-24, Inter et le résidu `.row`. A11/A12/A13 sont documentées et conservées. LOT 0.3 (CI/CD) est `BLOCKED` (accès CI indisponible) et ne bloque rien. Toutes les validations d'exécution restent `NOT_RUN` et sont regroupées en Phase 6. Registre central : `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md`.**

**Priorité immédiate (v1.4, 31 décembre 2026) : `origin/main` est à `f81a61e` (LOT 2.4 intégré : injection `Package.resolved` dans `make-ipa.sh`, audit et procédure livrés ; génération du fichier racine sur Mac toujours en attente, VD-11 Phase 6). **LOT 4.5 (Lecteur vidéo) traité en audit statique** : `docs/audits/lot-4-5-lecteur.md` livré, aucun code Swift modifié ; constats C1–C5 consignés au registre (RP-27), arbitrages A1–A4 proposés en attente de décision utilisateur. Prochains lots candidats dans l'ordre de la roadmap §5 : **LOT 4.6 (Recherche)** — inventaire des moteurs et architecture transverse, réalisable statiquement — ou sous-lots arbitrés issus des A1–A4 du LOT 4.5 et des A3/A4/A5 en attente. LOT 4.8 reste `IN_PROGRESS` (arbitrage « skeletons silencieux » séparé requis). Toutes les validations d'exécution restent `NOT_RUN` et regroupées en Phase 6.**

**Priorité immédiate (v1.5, 31 décembre 2026) : `origin/main` est à `41829ab` (LOT 4.5 intégré : audit statique du lecteur, RP-27, arbitrages A1–A4 en attente). **LOT 4.6 (Recherche) traité en audit statique** : `docs/audits/lot-4-6-recherche.md` livré, aucun code Swift modifié ; inventaire de 5 moteurs et 3 écrans, constats C1–C9 consignés au registre (RP-28) dont du code mort en chaîne (`YouTubeSearchBar`, `MediaTextFieldStyle`, `YouTubeSearchClient`/`YouTubeSearchParser`) ; architecture transverse cible proposée en réutilisant l'existant ; arbitrages A1–A5 en attente de décision utilisateur. Restent ouverts : A1–A4 (LOT 4.5), A3/A4/A5 (LOT 3.1), RP-14, RP-15, RP-22, RP-24, RP-26 (arbitrage « skeletons silencieux » LOT 4.8), Inter, résidu `.row`. Prochaine étape : arbitrages A1–A5/A1–A4 puis lots Phase 5 préparables statiquement (5.3, 5.4) — ne pas enchaîner sans OK utilisateur. Toutes les validations d'exécution restent `NOT_RUN` et regroupées en Phase 6.**

**Priorité immédiate (v1.6, 31 décembre 2026) :** `origin/main` reste à `1cd563d` ; les corrections LOT 4.6 A1–A5 sont **non commitées et non poussées** sur `vibe/lot-4-6-search-4960dd`. Code mort A1 supprimé avec tests YouTube réécrits sur `searchPage` ; `SearchDebouncer` et jetons A2/A5 mutualisés dans `EnglobeDCore` ; `.searchable` Music A3 ; erreurs/partiels IPTV/Twitch et annulations A4 corrigés sans unifier les modèles métier. Trois tests de debounce sont ajoutés. Preuves locales : parité 364 clés/15 catalogues, JSON, 928 clés `L(` avant/après, `git diff --check` et revue statique. **Toutes les validations Swift, builds, CI et recettes Apple TV restent `NOT_RUN` en Phase 6** ; RP-28 reste ouvert. Ne pas commencer le LOT 5.3 sans nouvel OK utilisateur. Les arbitrages hors de ce lot et leurs statuts historiques sont inchangés.

**Priorité immédiate (v1.7, 31 décembre 2026) :** base `main` @ `e725d78870801021476467b602798702f17c9882`, confirmée identique à `origin/main` au précontrôle. **LOT 4.5-C6-R6 (P1-3, propriété des leases IPTV) implémenté localement sur `vibe/lot-4-5-c6-r6-57eaeb`, sans commit ni push, après approbation humaine du contrat owner-token.** Le lease distingue pending/open, `PlayRequest` porte l’owner, les transferts et libérations sont owner-aware, les reprises après await revalident owner/résolution/génération, et le prefetch n’altère plus le format global de la session active. Dix-neuf tests IPTVKit déterministes sont ajoutés mais **non exécutés**. Contrôles locaux : `git diff --check`, délimiteurs, recherche des anciennes API, JSON et parité 364 clés/15 catalogues. **Statut : `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` ; acceptation fonctionnelle BLOQUÉE et RP-29/P1-3 ouvert** jusqu’à la compilation, aux tests Swift/Tasks réels et à la recette Apple TV. Rapport : `docs/audits/lot-4-5-c6-r6-iptv-leases.md` ; preuves : `docs/validation.md`. Ne pas enchaîner un autre lot sans nouvel OK utilisateur.

**Priorité immédiate (v1.8, 31 décembre 2026) :** **LOT 4.5-C6-R6-C2** corrige localement les cinq défauts P1 de l’audit indépendant V1 sur la même branche et la même base, sans commit ni push. Le load moteur et les callbacks state/phase utilisent désormais un gate génération + requête + owner ; les abonnements sensibles sont recréés par load. Le retry valide le résultat de réouverture, le breaker applique des événements séquencés par provider et le prefetch possède une identité distincte qui restaure les erreurs anti-ban pertinentes sans prendre l’owner actif. **31 tests C2 sont ajoutés et les 19 tests R6 conservés ; tous restent `NOT_RUN`.** Contrôles statiques seulement : `git diff --check`, revue des await/callbacks/libérations, manifestes inchangés, délimiteurs lexicaux de 30 fichiers Swift sans échec, JSON valide, parité YouTube 364 clés / 15 catalogues, scan de motifs de secrets à zéro et intégrité du fichier de tests R6. **Statut : CORRECTIONS IMPLÉMENTÉES — VALIDATION DIFFÉRÉE ; RP-29/P1-3 reste ouvert.** Compilation, six suites, câblage du singleton TV/AetherEngine réel, builds et recette Apple TV restent requis. Preuves : `docs/validation.md` et section C2 de `docs/audits/lot-4-5-c6-r6-iptv-leases.md`. Ne pas enchaîner un autre lot sans nouvel OK utilisateur.

**Suivi transverse — Twitch proxy-only (31 décembre 2026) :** base `main` @ `7d36b42`, branche `vibe/twitch-proxy-only-cd0b3f`, sans commit ni push. Après deux arbitrages utilisateur, le fallback automatique VOD-delay/Usher est supprimé et les erreurs `proxyUnavailable` / `proxyPassthrough` sont propagées explicitement. Les proxys community et personnalisés, leurs configurations, les signatures publiques et les valeurs `delay`/`mute`/`off` sont conservés. `TwitchService` ne récupère plus d’OAuth pour la résolution de playback. L’écran Réglages affiche `Proxy only` et présente l’ancienne préférence comme héritée, sans la modifier. Quatre tests sans réseau sont ajoutés mais **non exécutés**. **Statut : `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` ; RP-31 ouvert** jusqu’à la compilation, à la suite TwitchKit, à l’essai des proxys réels et à la recette Apple TV. Aucun durcissement restrictif des URLs n’est appliqué sans arbitrage de compatibilité. Rapport : `docs/audits/twitch-proxy-only.md` ; preuves : `docs/validation.md`.

**Priorité immédiate (v1.9, 1er janvier 2027) :** `main` @ `176e6cbe36e2281f8e2150582fce1f0c166a7a37`, identique à `origin/main` au précontrôle. **LOT 4.7-1 (Shuffle YouTube Music) livré** : commit `176e6cb` poussé sur `main` ; audit post-push `PASS_WITH_RESERVATIONS` (livraison Git conforme, câblage `originalQueueIDs` cohérent statiquement, aucun défaut fonctionnel démontré ; **aucun test, build CI ni recette Apple TV sur ce SHA**). **LOT 4.7-1-R** : correction documentaire de `docs/validation.md` **non commitée** (working tree préservé intact). **LOT 4.7-2** : audit produit/UX/architecture Music en lecture seule livré (rapport hors dépôt) ; **décisions produit validées le 1er janv. 2027** : mini-player : une insertion par surface (écran principal via `MainViewContent.safeAreaInset` ; surfaces `fullScreenCover` via `.musicMiniPlayerOverlay` — finding NP-01 initial corrigé par le LOT 4.7-2-A-R, voir v2.0), pas de reprise audio automatique après relance (persistance conservée, restauration de la file ≠ reprise audio), branches Music de `PlayerScreen` conservées en legacy défensif sans retrait avant preuve de non-régression, vitesse/sleep timer via Options uniquement sans raccourci direct. Découpage **LOT 4.7-2-A…D** formalisé en section LOT 4.7 (périmètre, fichiers, tests, critères d’acceptation, retour arrière, risques pour chaque sous-lot). **Prochaine étape : LOT 4.7-2-A (mini-player : cartographie et non-régression, reformulé par le LOT 4.7-2-A-R), en attente d’autorisation explicite utilisateur.** Les validations CI et Apple TV du LOT 4.7-1 restent des réserves explicites (Phase 6) et ne bloquent pas la phase documentaire. Ne pas enchaîner un autre lot sans nouvel OK utilisateur.

**Priorité immédiate (v2.0, 1er janvier 2027) — correctif NP-01 (LOT 4.7-2-A-R) :** le finding NP-01 de l’audit LOT 4.7-2 (« double insertion structurelle du mini-player », P1) est **invalide** — erreur d’audit démontrée par la re-lecture avec numéros de ligne : les trois appels à `.musicMiniPlayerOverlay` (`PlayFlow.swift:161, 210, 215`) sont exclusivement situés dans les closures de `fullScreenCover` (Versions, Player vidéo, Collection YouTube), le contenu sous-jacent étant masqué pendant la présentation ; l’écran principal possède sa propre insertion (`MainViewContent.swift:124-135`, via `safeAreaInset`). Il s’agit d’une **insertion par surface**, sans double apparition simultanée démontrée ; le modifier porte en outre un `@FocusState` local pour le bouton d’ouverture du mini-player. **Conséquence : aucune suppression du modifier** (toute suppression constituerait une régression fonctionnelle démontrée sur trois surfaces) ; le LOT 4.7-2-A est reformulé en « Mini-player : cartographie et non-régression » (section LOT 4.7) — documenter les points d’insertion, les règles de visibilité, le focus local, vérifier les tests existants, proposer des tests de non-régression si automatisables, définir la recette Apple TV des trois covers. Nouveau constat NP-01 : « Cartographie des insertions du mini-player clarifiée » — état `INTENTIONAL_CHANGE` documentaire / erreur d’audit corrigée ; risque `NOT_VERIFIED` pour le comportement réel sur Apple TV ; action : préserver les deux mécanismes et documenter leur périmètre. Rapport d’audit initial (`/tmp/lot-4-7-2-audit/LOT-4.7-2-AUDIT.md`) conservé comme **source historique erronée sur NP-01**, sans réécriture silencieuse ; addendum correctif hors dépôt. Aucune validation d’exécution ajoutée ; ne pas enchaîner un autre lot sans nouvel OK utilisateur.

**Priorité immédiate (v2.1, 1er janvier 2027) — LOT 4.7-2-B3-3 (Lyrics Lifecycle) :** correction durable du cycle de vie des paroles livrée statiquement (`IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN`, détail en section LOT 4.7) : tâche de paroles désormais suivie et annulée (`start()`/`stop()`/relance dans `loadExtras`), ticket de génération réutilisant `YouTubeMusicQueueGeneration` (type public déjà testé) gardant la publication et la fin de chargement, signal model `lyricsLoadFinished` consommé par `MusicNowPlayingContentView.showsLyrics` — le workaround vue de B3-1 (`@State` + `onChange`) est retiré et le **gap B3-2** (réouverture de Now Playing après un chargement terminé vide) est clos durablement. Pipeline audio, engine, transport, queue et navigation **inchangés** ; `PlayerView+Live.swift` volontairement non touché. **Tests non exécutés (toolchain absente)** ; recette Apple TV requise (chargement, annulation, changements rapides de morceaux, réouverture Now Playing, synchronisation des paroles). `docs/validation.md` volontairement non modifié (protection standing utilisateur) — les preuves d’exécution seront consignées dans `docs/validation.md` sous autorisation explicite. Prochains lots candidats : arbitrages code mort Now Playing issus de l’audit B3-2 (RP-19/A11 et closures directes — `KEEP_PENDING_DECISION`), puis B2/B4 ; **ne pas enchaîner sans OK utilisateur**.

**Priorité immédiate (v2.2, 1er janvier 2027) — LOT 4.7-2-B3-2 (nettoyage ciblé Now Playing) :** base initiale `main` @ `ff8b008384acdff98c96c5e0fdd5e623c728173f`, identique à `origin/main` au précontrôle initial ; modifications locales **non commitées et non poussées à ce stade**, puis **intégrées et poussées sur `main` dans `106be989cde2fc77752bda104c6152f87b791ac5`**. Après re-vérification repo-wide et historique, suppression de `MusicSleepTimerLabel.swift` et de la seule chaîne directe inactive de choosers dans `MusicNowPlayingView`/`MusicNowPlayingContentView`. Les Options (`MusicNowPlayingOptionsView`, `MusicChooserPanel`, `Chooser`) restent la voie active pour vitesse et Sleep Timer ; `needsInitialFocus` et `restoreFocusIfNeeded` sont conservés, avec `isChooserPresented: false` pour l’ancien chemin direct. `MusicNowPlayingStateView` reste conservé pour RP-19/A11, de même que `MediaContentStateView`, `MediaEmptyStateView` et `MediaLoadingView` ; pour ces composants Media, les consommateurs de production ne sont plus démontrés, sans conclusion d’inutilité définitive ni arbitrage produit présumé. Dans `PlayerView+Skip.swift`, le catch explicite de `MusicError.cancelled` (`error == .cancelled`, lignes 146-147) évite que l’annulation mappée par `LrcLibClient` tombe dans le journal d’erreur générique ; les autres erreurs et le mécanisme B3-3 sont inchangés. `git diff --check` et les contrôles d’empreintes passent ; Swift/Xcode absents, donc compilation tvOS, suites de tests et build `NOT_RUN`, comportement runtime/focus/Legacy `NOT_VERIFIED`. Aucun run CI n’est démontré sur `106be98`, la recette Apple TV est `NOT_RUN` et le focus comme le scroll des paroles sont `NOT_VERIFIED`. `docs/validation.md` et les archives RP-19/A11 sont inchangés. Revue/livraison du cleanup intégrée dans `106be98` ; validation CI sur ce SHA et recette Apple TV toujours requises ; **ne pas enchaîner B2 ou un autre lot sans OK utilisateur**.
