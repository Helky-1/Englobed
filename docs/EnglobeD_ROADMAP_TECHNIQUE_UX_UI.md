# EnglobeD — Roadmap technique & UX/UI

> **Document de pilotage** — version 1.0<br>
> **Date de référence de l'audit :** 30 décembre 2026<br>
> **Branche auditée :** `main`<br>
> **HEAD audité :** `0e477c7` — `build(deps): met a jour AetherEngine 7.85.0 -> 7.87.0`<br>
> **État Git rapporté :** working tree propre, synchronisé avec `origin/main`<br>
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

### 3.2 Statuts de validation

Utiliser exclusivement des statuts explicites :

- `À faire`
- `En analyse`
- `Prêt à implémenter`
- `Implémenté — non compilé`
- `Compilé — tests non exécutés`
- `Tests exécutés — recette appareil requise`
- `Validé`
- `Bloqué`
- `Abandonné` (avec justification)

Ne jamais employer « terminé » ou « validé » si les preuves correspondantes n'existent pas.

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
- Un lot doit être facilement revertable.

---

# 4. Roadmap détaillée

## PHASE 0 — Baseline et stabilisation AetherEngine 7.87.0

**Priorité : P0 — Bloquant**<br>
**But :** obtenir une baseline fiable avant les refactorings et évolutions UX/UI.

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

**Statut : `Implémenté — non compilé`** (lot documentaire : compilation non applicable ; en attente de validation utilisateur pour passer à `Validé`).

Résultats réellement obtenus (preuves : `docs/validation/LOT-0.1-PREPARATION.md` et `docs/validation/LOT-0.1-TEST-MATRIX.md`, branche `vibe/lot-0-1-preparation-82a11d`, non commités) :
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
- **P3** : divergence de pilotage — le présent journal marquait tout « À faire » alors que `docs/validation.md` documente des travaux mergés (convergence YouTube, DS-2, phases 1A–1F, R9/R10/R13) ; arbitrage utilisateur requis, hors périmètre de ce lot ;
- **Contradiction Git** : le présent fichier n'existe pas sur `main` (introduit par `2449505` sur `vibe/add-roadmap-ux-ui-a8faa7`) ; restauré à l'identique dans l'arbre de travail pour ce suivi.

Dépendances identifiées : LOT 0.2 requiert un Mac avec Xcode 27+ et SDK tvOS 26.6, un clone complet (ou `BUILD_NUMBER` fixé) et le réseau pour la résolution SPM ; les suites StremioKit et YouTubeMusicKit résolvent `YouTubeKit` en local.

Conditions de passage au LOT 0.2 : validation utilisateur du présent suivi ; environnement Mac vérifié (`xcodebuild -version`, SDK tvOS 26.6) ; exécution consignée dans `docs/validation.md` (SHA, versions, commandes, logs) — voir les commandes préparées en `docs/validation/LOT-0.1-PREPARATION.md` §7.

### LOT 0.2 — Build et tests sur environnement compatible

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

**Priorité : P1 — Haute**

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

- inventorier les vues de contenu ;
- comparer les skeletons ;
- comparer les états vides et erreurs ;
- distinguer les variantes réellement métier ;
- définir les composants partagés ;
- documenter les paramètres et règles de focus ;
- migrer progressivement.

### LOT 2.4 — Reproductibilité des dépendances

- vérifier les pratiques SPM du dépôt ;
- déterminer si `Package.resolved` doit être versionné ;
- contrôler les résolutions transitives ;
- documenter la stratégie de mise à jour ;
- éviter les changements de versions non liés au lot.

### LOT 2.5 — Tests du lecteur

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

- examiner les 18 appels `Theme.font` ;
- comparer avec `Design.font` ;
- vérifier tailles, poids, line height et lisibilité TV ;
- préserver les usages spécifiques justifiés ;
- contrôler le rendu sur plusieurs tailles de texte ;
- éviter les changements globaux non mesurés.

Critère : une source de vérité typographique, avec exceptions documentées.

### LOT 3.3 — Focus tvOS

- inventorier `mediaFocus`, `focusLift` et styles natifs ;
- examiner les 5 usages `mediaFocus` et 2 `focusLift` signalés ;
- vérifier focus initial, déplacement, retour et focus après modal ;
- vérifier les états selected/focused/pressed/disabled ;
- préserver l'exception violette Live TV si elle est toujours pertinente ;
- tester les transitions et la lisibilité à distance.

Critère : système prévisible et homogène, exceptions explicites.

### LOT 3.4 — Boutons

- inventorier les sept ButtonStyles ;
- analyser les différences visuelles et fonctionnelles ;
- définir les variantes utiles ;
- partager l'implémentation lorsque pertinent ;
- préserver les comportements tvOS natifs ;
- vérifier tailles de cibles et focus.

### LOT 3.5 — Composants partagés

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

- analyser l'overlay ;
- analyser timeline et seek ;
- analyser les contrôles ;
- analyser menus audio et sous-titres ;
- analyser focus et disparition des contrôles ;
- distinguer commandes fréquentes et réglages avancés ;
- proposer une vue d'informations techniques facultative ;
- n'afficher que les informations réellement disponibles.

### LOT 4.6 — Recherche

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

### LOT 4.8 — Accessibilité et confort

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

# 5. Dépendances et ordre recommandé

| Ordre | Lot | Dépendance principale |
|---:|---|---|
| 1 | 0.1 Préparation validation | Aucune |
| 2 | 0.2 Build et tests | 0.1 |
| 3 | 0.3 CI/CD | 0.1, idéalement 0.2 |
| 4 | 0.4 Recette Apple TV | 0.2 |
| 5 | 1.1 à 1.6 Fiabilisation | Baseline 0 |
| 6 | 2.1 Convergence YouTube | 1.3 |
| 7 | 2.2 Refactoring | Tests et baseline |
| 8 | 2.3 États UI | Inventaire UI |
| 9 | 2.4 Dépendances | Audit SPM |
| 10 | 2.5 Tests lecteur | 0.2 |
| 11 | 3.1 Tokens | Inventaire DS |
| 12 | 3.2 Typographie | 3.1 |
| 13 | 3.3 Focus | 3.1 |
| 14 | 3.4 Boutons | 3.1, 3.3 |
| 15 | 3.5 Composants | 3.1 à 3.4 |
| 16 | 4.1 Shell | DS stabilisé |
| 17 | 4.2 à 4.4 Contenus | DS stabilisé |
| 18 | 4.5 Lecteur | Recette lecteur |
| 19 | 4.6 Recherche | Audit des moteurs |
| 20 | 4.7 Music | DS stabilisé |
| 21 | 4.8 Accessibilité | Parcours stabilisés |
| 22 | 5.1 à 5.4 Optimisations | Mesures et baseline |

---

# 6. Définition de terminé (DoD)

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

| Lot | Statut | Date | Référence commit/PR | Notes |
|---|---|---|---|---|
| 0.1 | Implémenté — non compilé | 30 déc. 2026 | `docs/validation/LOT-0.1-PREPARATION.md`, `docs/validation/LOT-0.1-TEST-MATRIX.md` (branche `vibe/lot-0-1-preparation-82a11d`, non commité) | Lot documentaire : livrables produits, contrôles statiques exécutés ; compilation non applicable ; en attente de validation utilisateur |
| 0.2 | À faire | — | — | Build/tests sur environnement Xcode |
| 0.3 | À faire | — | — | Alignement CI |
| 0.4 | À faire | — | — | Recette Apple TV |
| 1.x | À faire | — | — | Fiabilisation fonctionnelle |
| 2.x | À faire | — | — | Architecture |
| 3.x | À faire | — | — | Design System |
| 4.x | À faire | — | — | UX/UI |
| 5.x | À faire | — | — | Optimisations |

---

## 8. Rappel de périmètre

Cette roadmap est une proposition construite à partir d'un audit statique. Les constats, chemins, métriques, versions et noms de symboles doivent être revalidés dans le dépôt avant implémentation. En cas de divergence, le code et l'état Git actuels font foi.

**Priorité immédiate : LOT 0.1 — préparer proprement la validation AetherEngine 7.87.0 sans prétendre effectuer un build avant qu'un environnement Xcode soit disponible.**
