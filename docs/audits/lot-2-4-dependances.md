# LOT 2.4 — Reproductibilité des dépendances : audit et corrections

- **Date** : 31 décembre 2026
- **Base** : `main` @ `fdd69589f594da67969216ddd79560e53c9bab25` (inchangé depuis le dernier commit documentaire connu)
- **Branche** : `vibe/lot-2-4-e8e10b` (travail non commité, en attente d'autorisation de commit/push)
- **Statut** : `IMPLEMENTED` (statique : injection script + documentation) + `STATICALLY_REVIEWED` + `NOT_RUN`. Le fichier `Package.resolved` racine n'est **pas généré** dans le sandbox (toolchain Swift absente) : sa génération initiale sur Mac est une action restante, pas une preuve acquise.

## 1. Objectif et périmètre (fiche de lancement)

Rendre les builds reproductibles à date en arbitrant le versionnement de `Package.resolved` (absent du dépôt, RP-05) et en documentant la stratégie de mise à jour des dépendances SPM. Hors périmètre : tout changement de version de dépendance non lié au lot — **aucune version n'a été modifiée**.

## 2. Audit de l'existant (constats vérifiés sur `fdd6958`)

### 2.1 Fichiers `Package.resolved`

- **Aucun** fichier `Package.resolved` dans le dépôt (`find` exhaustif, hors `.git`).
- **Jamais tracké** dans l'historique Git (`git log --all -- "*Package.resolved"` vide).
- **Non exclu** par `.gitignore` (contenu : `build/`, `.build/`, `*.xcodeproj/`, `.DS_Store`, `*.ipa`, `project.gen.yml`, `*.xcuserdata/`, `xcuserdata/`, `DerivedData/`) : le fichier est simplement absent, aucune règle à corriger.

### 2.2 Graphe de dépendances SPM

- 8 packages locaux en `path` sous `Packages/` : `AetherEngineFeatures`, `AetherEngineHeights`, `EnglobeDCore`, `IPTVKit`, `StremioKit`, `TwitchKit`, `YouTubeKit`, `YouTubeMusicKit`. Dépendances inter-packages locales : `StremioKit` → `YouTubeKit`, `YouTubeMusicKit` → `YouTubeKit`.
- **Une seule dépendance distante** dans tout le dépôt : AetherEngine `https://github.com/superuser404notfound/AetherEngine`, pin `exact: "7.87.0"`, déclarée dans `Packages/AetherEngineFeatures/Package.swift:33-35` et `Packages/AetherEngineHeights/Package.swift:34-36` (traits distincts selon le variant).
- **Dépendances transitives flottantes** : FFmpegBuild, LibDovi, LibTrueHD, SMBClient sont résolues au build via des planchers `upToNextMinor` amont. Dérive déjà constatée et consignée dans `docs/validation.md` (30/12/2026, migration 7.85.0 → 7.87.0) : FFmpegBuild 4.2.2 → 4.4.0, LibDovi 2.2.0 → 2.3.0, LibTrueHD 3.2.1 → 3.3.0 ; SMBClient 0.3.1 inchangé. **Preuve que deux builds à des dates différentes ne lient pas nécessairement les mêmes versions** (RS-07 / RP-05).
- **Point clé de cadrage** : les six packages testés en CI (`EnglobeDCore`, `YouTubeKit`, `YouTubeMusicKit`, `StremioKit`, `IPTVKit`, `TwitchKit`) n'ont **aucune dépendance distante** — leurs tests sont déjà reproductibles. Seule la construction de l'application (graphe AetherEngine) dérive. Aucun `Package.resolved` n'est donc nécessaire pour `swift test --package-path Packages/<un-des-six>`.

### 2.3 Contrainte structurelle : projet Xcode généré

- Le projet est généré par XcodeGen (`project.yml` → `EnglobeD.xcodeproj`) et `*.xcodeproj/` est gitignored. L'emplacement standard du fichier de résolution d'un projet Xcode, `EnglobeD.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`, tombe donc dans un répertoire ignoré : **versionner la résolution exige un emplacement stable hors du projet généré, plus une étape d'injection dans le build**.
- `scripts/make-ipa.sh` enchaîne `xcodegen generate` puis `xcodebuild` sans aucune étape de résolution explicite ; le variant est choisi par `HEIGHT_CHANNELS=on/off` (substitution du package `AetherEngineFeatures`/`AetherEngineHeights` par `sed`).

### 2.4 CI

- `bitrise.yml` (workflow `build_ipa`) : six suites `swift test` puis `make-ipa.sh`. `codemagic.yaml` : quatre suites (RP-01, reporté) puis `make-ipa.sh`. `.github/workflows/build-ipa.yml` : `workflow_dispatch` manuel (RP-03, reporté), six suites puis `make-ipa.sh`.
- **Aucune** des trois configurations n'épingle ni ne consigne les versions transitives résolues ; chaque run résout à neuf. Aucune différence local/CI observable : il n'existe aucune résolution locale de référence (ni `.build/`, ni `Package.resolved`).

### 2.5 Diagnostic

La configuration actuelle **ne garantit pas** la reproductibilité des builds de l'application : la dérive documentée des versions transitives (2.2) le démontre. La cohérence entre développeurs et la stabilité Bitrise ne sont pas garanties pour le graphe AetherEngine. En revanche, les versions sont « maîtrisées » pour la dépendance directe (pin `exact` AetherEngine 7.87.0) et les tests des six packages sont reproductibles par construction (zéro dépendance distante).

## 3. Arbitrage utilisateur

**Décision du 31 décembre 2026 : versionner `Package.resolved` (Option A).** Le fichier sera placé à la racine du dépôt (emplacement stable, non ignoré), injecté dans le workspace généré par `make-ipa.sh`, et renouvelé uniquement de manière volontaire sur Mac. La génération initiale ne peut pas être faite dans le sandbox (pas de `swift`, `xcodegen`, `xcodebuild`, pas de réseau) : elle est consignée comme action restante (§5), sans fabrication de pins ni de révisions.

## 4. Corrections appliquées

| Fichier | Modification | Justification |
|---|---|---|
| `scripts/make-ipa.sh` | Après `xcodegen generate`, injection du `Package.resolved` racine dans `EnglobeD.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` s'il existe (`mkdir -p` + `cp`) ; sinon avertissement explicite sur stderr que les transitives flottent | Rend la résolution reproductible dès que le fichier racine est commité, sans casser les builds existants en attendant sa génération. Emplacement unique : les trois CI appellent ce script, la correction les couvre toutes |
| `.gitignore` | **Inchangé** | `Package.resolved` racine n'est matché par aucune règle ; aucune correction nécessaire |
| `Packages/*/Package.swift`, `project.yml` | **Inchangés** | Aucune version modifiée (hors périmètre) ; pin `exact` AetherEngine déjà conforme |
| `bitrise.yml`, `codemagic.yaml`, `.github/workflows/build-ipa.yml` | **Inchangés** | Ils délèguent à `make-ipa.sh` ; les modifier avant l'existence du fichier casserait la CI. Durcissement éventuel (échec si fichier absent) = suite recommandée, après génération |

Limite assumée du variant `HEIGHT_CHANNELS=on` : si son graphe diffère du variant par défaut (LibTrueHD, trait `TrueHDObjectAudio`), SPM complète les pins manquants dans le workspace à la volée ; la procédure §5 demande de vérifier les deux variants et de fusionner les pins dans le fichier racine. Comportement non exécutable ici : `NOT_RUN`.

## 5. Procédure de génération initiale (à exécuter sur Mac, Xcode 27+ / XcodeGen)

```bash
# 1. Première résolution (le script avertit que le fichier racine est absent) :
bash scripts/make-ipa.sh

# 2. Copier la résolution effective à la racine et la relire (versions transitives) :
cp EnglobeD.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved ./Package.resolved
cat Package.resolved

# 3. Variant Heights : vérifier/compléter les pins spécifiques, puis fusionner à la racine :
HEIGHT_CHANNELS=on bash scripts/make-ipa.sh
# comparer EnglobeD.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
# avec le fichier racine et y reporter les pins additionnels éventuels

# 4. Consigner les versions liées dans docs/validation.md (VD-11), committer le fichier.
```

Après commit, tout build (local ou CI) injecte le fichier racine : la résolution est figée. Ne jamais committer un `Package.resolved` produit sans relecture des versions épinglées.

## 6. Stratégie de mise à jour des dépendances

- **AetherEngine (dépendance directe)** : pin `exact` dans `Packages/AetherEngineFeatures/Package.swift` et `Packages/AetherEngineHeights/Package.swift`. Toute montée de version = changement dédié, revue du diff amont des symboles utilisés, recette lecteur (précédent : migration 7.85.0 → 7.87.0 documentée dans `docs/validation.md`).
- **Dépendances transitives** : renouvellement **volontaire uniquement**, sur Mac — régénérer le fichier (§5), relire le diff des versions, consigner dans `docs/validation.md`, committer. Jamais de régénération silencieuse en CI.
- **Packages locaux** : aucune dépendance distante ; rien à épingler pour les six suites de tests.
- **Règle du lot** : aucun changement de version hors de ces deux procédures.

## 7. Vérifications

**Exécutées dans le sandbox (31/12/2026)** :
- `bash -n scripts/make-ipa.sh` : syntaxe OK.
- `git diff --check` : propre.
- Contrôles lexicaux de l'audit : absence de `Package.resolved` (find + historique Git), contenu de `.gitignore`, inventaire des dépendances distantes (`grep` `url:`/`exact:` sur tous les `Package.swift` et `project.yml`), lecture des trois configurations CI.
- `shellcheck` : absent du sandbox, non exécuté.

**Non exécutés (`NOT_RUN`, toolchain absente)** : génération du `Package.resolved` racine ; `xcodegen generate` ; compilation des deux variants ; six suites `swift test` ; résolution effective et consignation des versions liées (VD-11, Phase 6 étape 2) ; recette Apple TV. Rien dans ce lot ne déclaré `PASSED`.

## 8. Risques restants et suite

- RP-05 / RS-07 : **ouverts** jusqu'à la génération du fichier racine sur Mac et une preuve de build reproductible (Phase 6). L'injection script est `IMPLEMENTED` statiquement, sans preuve d'exécution.
- VD-11 : `BLOCKED` → reste Phase 6 étape 2 (consignation des versions effectivement liées).
- Suite recommandée : (1) générer le fichier sur Mac (§5) ; (2) run Bitrise `build_ipa` sur le SHA avec le fichier commité ; (3) durcir la CI (échec explicite si `Package.resolved` absent) après preuve du premier run reproductible ; (4) recenser les versions liées dans `docs/validation.md`.
