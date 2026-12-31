# ENGLOBED_MULTIPLATFORM_IPA_REPORT

- **Date de l’audit :** 31 décembre 2026, UTC.
- **Dépôt :** `Helky-1/Englobed`.
- **HEAD audité :** `e725d78870801021476467b602798702f17c9882` (`main`).
- **Périmètre :** audit initial en lecture seule, puis modifications locales strictement limitées aux écarts constatés. Aucun commit, push, déclenchement de build, build payant, changement au circuit breaker ou ouverture de P1-02.
- **Statut global :** socle commun existant conservé ; changements locaux validés statiquement seulement. Les trois builds sur le HEAD actuel et leur acceptation par Signulous restent à exécuter.
- **Photographie :** ce rapport fige l’état constaté à la fin de l’audit, avant la demande ultérieure de push direct sur `main` ; l’état Git après push est communiqué séparément.

## 1. Workflows existants découverts

### Dans le dépôt

- **GitHub Actions :** `.github/workflows/build-ipa.yml`, workflow `Build IPA`, déclenchement manuel `workflow_dispatch`. Il sélectionne la branche dans l’interface GitHub, vérifie Xcode, installe XcodeGen, contrôle la localisation, exécute les six suites SPM, appelle `scripts/make-ipa.sh` et publie `build/EnglobeD.ipa`.
- **Bitrise :** `bitrise.yml`, workflow `build_ipa`. Il enchaîne Git Clone avec historique complet, vérification Xcode/installation XcodeGen, localisation, six suites SPM, `scripts/make-ipa.sh`, création de `build/EnglobeD-unsigned.zip`, puis `deploy-to-bitrise-io` avec page publique désactivée.
- **Codemagic :** `codemagic.yaml`, workflow `englobed-tvos`, instance `mac_mini_m2`, Xcode `27.2`, groupe de variables `englobed`. L’absence d’événements `triggering` correspond à un lancement manuel avec choix de la branche dans Codemagic. La version auditée ne lançait que quatre suites et ne contrôlait pas la localisation.
- **Build commun :** `scripts/make-ipa.sh` existe et était déjà appelé par les trois plateformes. Il génère le projet avec XcodeGen, compile le scheme `EnglobeD`, applique une signature ad hoc, assemble manuellement `Payload/` et produit `build/EnglobeD.ipa`.
- **Configuration :** `project.yml` définit les cibles `EnglobeD` et `EnglobeDTopShelf`, la cible tvOS `26.6`, les entitlements, les ressources et les identifiants de bundle.
- **Packages :** les manifestes de `EnglobeDCore`, `YouTubeKit`, `YouTubeMusicKit`, `StremioKit`, `IPTVKit`, `TwitchKit`, `AetherEngineFeatures` et `AetherEngineHeights` sont présents. Il n’existe ni `Package.swift` racine ni `Package.resolved`.
- **Scripts :** aucun script de préparation Signulous dédié n’a été trouvé dans `scripts/`. Les autres scripts concernent la localisation et un diagnostic Stremio.

### Dans les services

- GitHub Actions est accessible avec `gh` : le workflow `Build IPA` est **actif**, identifiant `420463025`.
- Le build Bitrise historique lié dans `docs/validation.md` demande une authentification ; aucun connecteur Bitrise n’est disponible. La configuration courante du service, ses stacks et ses derniers runs ne peuvent donc pas être audités directement.
- Aucun connecteur Codemagic n’est disponible. La configuration effective du service, le groupe `englobed` et les runs ne peuvent pas être vérifiés.
- Aucun compte/connecteur Signulous n’est disponible. Seul le site public peut être consulté ; aucun upload ou test de signature n’a été tenté.

## 2. Workflows conservés

- Les trois workflows existants et leurs identifiants sont conservés ; aucun workflow parallèle n’a été créé.
- `scripts/make-ipa.sh` reste le point d’entrée de compilation unique pour GitHub Actions, Bitrise et Codemagic.
- Le scheme, les cibles, la configuration `Release`, la destination, les ressources, les entitlements et la logique de signature existante sont conservés.
- Bitrise conserve son clone complet, ses contrôles, son ordre de tests, son appel au script commun, son artifact ZIP et `is_enable_public_page: false`.
- Signulous reste hors des trois CI. Aucun certificat Apple, provisioning profile ou clé privée n’a été ajouté.
- La signature ad hoc existante n’a pas été supprimée : le script indique qu’elle est nécessaire pour conserver l’app group du Top Shelf. Aucun défaut Signulous démontré ne justifie de la retirer.

## 3. Workflows modifiés ou créés

Modifications **locales, non commitées et non poussées** :

- `.github/workflows/build-ipa.yml`
  - runner fixé à `xcode-27` au lieu de `macos-15`/`macos-14` ;
  - sélection d’un Xcode stable 27 ou supérieur et refus d’un SDK tvOS antérieur à `26.6` ;
  - utilisation du runner de tests commun ;
  - publication des rapports de tests même en cas d’échec ;
  - ajout du SHA-256, du manifeste et de `version.txt` à l’artifact IPA.
- `bitrise.yml`
  - remplacement de la boucle de tests par le runner commun, sans changer les six packages ;
  - enrichissement du ZIP existant avec SHA-256, manifeste, version et rapports ;
  - aucune modification de la compilation ou de la signature.
- `codemagic.yaml`
  - ajout des contrôles de localisation ;
  - ajout effectif de `YouTubeMusicKit` et `TwitchKit` via le runner commun, soit six suites ;
  - ajout du SHA-256, du manifeste et des rapports aux artifacts.
- `scripts/make-ipa.sh`
  - ajout de `build/EnglobeD.ipa.sha256` ;
  - ajout de `build/EnglobeD-metadata.txt` : commit, bundle ID, versions, variant, scheme, configuration, destination, signature, présence de `Package.resolved`, Xcode, Swift, SDK, XcodeGen et architectures du binaire.
- `scripts/test-packages.sh` **créé**
  - exécute les six commandes SPM existantes ;
  - conserve un log par package et `build/test-reports/summary.txt` ;
  - tente les six suites même après un échec, puis retourne un échec global.
- `README.md`
  - alignement du tableau CI sur Bitrise, Codemagic, les six suites et les nouveaux artifacts.
- `ENGLOBED_MULTIPLATFORM_IPA_REPORT.md` **créé** pour ce rapport.

## 4. État de Bitrise `build_ipa`

- Le workflow réel du dépôt correspond aux six étapes décrites dans la mission ; il n’a pas été recréé.
- Dernière preuve consignée dans `docs/validation.md` : [build Bitrise `8dcd73ff…`](https://app.bitrise.io/app/d4e41604-d346-46ed-9fd1-382ead3c3ea7/build/8dcd73ff-10c4-4259-aacb-323d2d63322d), sur `main` au commit `7690411`, Xcode `27.3 (27C47)`, `ExitCode: 0` en 7,2 minutes.
- Ce run historique a validé la localisation, six suites, la compilation app/Top Shelf et un ZIP de 18,93 MiB. Il ne valide **pas** le HEAD `e725d78` ni les modifications locales.
- Chemin réel de l’IPA avant archivage : `build/EnglobeD.ipa`. Chemin déployé : `build/EnglobeD-unsigned.zip`.
- Après modification locale, le ZIP doit aussi contenir `EnglobeD.ipa.sha256`, `EnglobeD-metadata.txt`, `version.txt` et `test-reports/`.
- La version Xcode n’est pas fixée dans `bitrise.yml` : elle dépend de la stack choisie dans Bitrise. Le step actuel l’affiche mais ne la contraint pas.
- **Non vérifié :** configuration effective du service, déclenchement manuel/choix de branche, stack courante, derniers runs, artifact courant et compatibilité Signulous. Aucun run Bitrise n’a été lancé.

## 5. État de GitHub Actions

- Le workflow distant est actif et manuel. La sélection de branche est fournie par l’interface `workflow_dispatch` ; aucun trigger push/PR n’est ajouté.
- Aucun run trouvé pour le HEAD actuel `e725d78870801021476467b602798702f17c9882`.
- Dernier run visible lors de l’audit : [52615494009](https://github.com/Helky-1/Englobed/actions/runs/52615494009), `cancelled`, SHA `5378b6cb2c9628fae5f4ee24fbd84b735047609f`.
- Dernier succès visible : [52404510350](https://github.com/Helky-1/Englobed/actions/runs/52404510350), SHA `3705e9bed3615810ff7aa6259b0468f13abfbd0f`. Les six suites, le build et l’upload étaient verts.
- Ce succès historique utilisait **Xcode 26.3 (17C529)** et le **SDK tvOS 26.2**. L’IPA correspondant déclare `MinimumOSVersion=18.0`. Il est antérieur à la migration du projet vers tvOS 26.6 et ne constitue pas une preuve pour le HEAD actuel.
- Défaut concret corrigé localement : l’ancien sélecteur acceptait Xcode 26 et les runners `macos-14`/`macos-15`, sans garantir le Xcode 27+/SDK 26.6 requis. Le runner documenté [`xcode-27`](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) est maintenant utilisé avec un contrôle explicite du SDK.
- Les modifications locales ne sont pas sur GitHub ; le workflow distant reste inchangé. Aucun dispatch n’a été effectué.

## 6. État de Codemagic

- Le workflow `englobed-tvos` existait déjà et est conservé.
- La [documentation Codemagic](https://docs.codemagic.io/yaml-basic-configuration/yaml-getting-started/) confirme qu’un workflow sans événements `triggering` se lance manuellement et que l’utilisateur choisit la branche et le workflow dans **Start new build**.
- Xcode `27.2` et `mac_mini_m2` sont déclarés dans le YAML.
- Défauts constatés avant modification : quatre suites seulement (`EnglobeDCore`, `YouTubeKit`, `StremioKit`, `IPTVKit`), absence de `YouTubeMusicKit` et `TwitchKit`, absence de contrôle de localisation et absence de manifeste SHA-256/toolchain.
- Ces écarts sont corrigés dans le fichier local. La compilation utilise toujours `scripts/make-ipa.sh`.
- **Non vérifié :** présence et contenu du groupe de secrets `englobed`, configuration effective du service, runs, artifacts et acceptation Signulous. Aucun build Codemagic n’a été lancé.

## 7. Utilisation de `scripts/make-ipa.sh`

Le script commun est utilisé par les trois plateformes avant et après cette mission.

| Paramètre | Valeur commune |
|---|---|
| Projet généré | `EnglobeD.xcodeproj` via XcodeGen et `project.gen.yml` |
| Scheme | `EnglobeD` |
| Cibles | `EnglobeD`, `EnglobeDTopShelf` |
| Configuration | `Release` |
| Destination | `generic/platform=tvOS` |
| Produits | `Release-appletvos` |
| Deployment target | tvOS `26.6` |
| Langage app | Swift 5 |
| Manifestes SPM | `swift-tools-version: 6.1` |
| Xcode | 27 ou supérieur requis |
| Export | Assemblage manuel de `Payload/` avec `zip`, pas d’`xcodebuild -exportArchive` |
| Signature pendant le build | `CODE_SIGNING_ALLOWED=NO`, `CODE_SIGNING_REQUIRED=NO` |
| Signature finale du script | Ad hoc sur frameworks/dylibs, extension et app, avec entitlements |
| Sortie | `build/EnglobeD.ipa` |

Le numéro de build utilise le nombre de commits ; un clone superficiel échoue sauf si `BUILD_NUMBER` est fourni. GitHub et Bitrise clonent avec l’historique complet.

`Package.resolved` est absent. Le script l’injecte s’il existe, sinon il avertit que les dépendances transitives flottent. Le nouveau manifeste enregistre `package_resolved=present` ou `missing`.

## 8. Compatibilité Signulous

### Éléments préservés

- Bundle ID par défaut `com.englobed.tv` et extension `com.englobed.tv.topshelf`.
- App group `group.com.englobed.tv` pour l’app et le Top Shelf.
- Structure `Payload/EnglobeD.app`, extension dans `PlugIns/`, ressources, assets, polices et localisations.
- Configuration tvOS, ATS `NSAllowsArbitraryLoads`, métadonnées de version et architectures enregistrées par `lipo` dans le nouveau manifeste.
- Aucun certificat ou profil Apple ajouté dans les CI.

### Limite de preuve

Le [site public Signulous](https://www.signulous.com/) indique accepter l’upload d’IPA personnels et assurer la signature cloud avec entitlements. Cela ne démontre pas l’acceptation de chaque IPA EnglobeD.

L’IPA historique GitHub contient bien l’app et le Top Shelf ainsi que `_CodeSignature/CodeResources`, sans `embedded.mobileprovision`. Le script applique néanmoins une **signature ad hoc** : « non signée » doit donc être compris comme « sans signature de distribution Apple », pas comme absence totale de signature.

La compatibilité directe reste **non prouvée** pour GitHub Actions, Bitrise et Codemagic. Pour chaque IPA, il faut vérifier dans Signulous puis sur Apple TV :

1. re-signature de l’app et de l’extension sans perte des entitlements ;
2. bundle ID et app group compatibles avec le profil Signulous ;
3. installation et lancement sur tvOS 26.6 ;
4. Top Shelf, ressources, polices, localisation et architecture ;
5. fonctionnement IPTV/addons HTTP soumis à l’ATS ;
6. version, build number et comportement après réinstallation.

Un `BUNDLE_ID` personnalisé demande en outre une validation spécifique du profil et de l’app group. Les trois configurations locales utilisent la valeur par défaut.

## 9. Commandes de build

### Tests communs

```bash
bash scripts/test-packages.sh
```

Le runner exécute exactement :

```bash
swift test --package-path "Packages/EnglobeDCore"
swift test --package-path "Packages/YouTubeKit"
swift test --package-path "Packages/YouTubeMusicKit"
swift test --package-path "Packages/StremioKit"
swift test --package-path "Packages/IPTVKit"
swift test --package-path "Packages/TwitchKit"
```

### IPA commun

```bash
bash scripts/make-ipa.sh
# Variante documentée :
BUNDLE_ID=com.englobed.tv HEIGHT_CHANNELS=off bash scripts/make-ipa.sh
```

La compilation interne reste :

```bash
xcodebuild build \
  -project EnglobeD.xcodeproj \
  -scheme EnglobeD \
  -configuration Release \
  -destination "generic/platform=tvOS" \
  -derivedDataPath "build/DerivedData" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  MARKETING_VERSION="$APP_VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER"
```

Bitrise archive ensuite le même IPA et ses preuves dans `build/EnglobeD-unsigned.zip`. GitHub Actions et Codemagic publient l’IPA directement avec les fichiers de preuve.

## 10. Résultats des tests

### Exécution locale pendant cette mission

- `swift`, `xcodebuild` et `xcodegen` sont absents du sandbox Linux : **six suites SPM `NOT_RUN`**, compilation tvOS `NOT_RUN`, génération d’IPA `NOT_RUN`.
- `bash -n scripts/make-ipa.sh` : OK.
- `bash -n scripts/test-packages.sh` : OK.
- Parsing YAML des trois configurations : OK.
- `bash -n` de chaque script extrait des trois configurations : OK.
- JSON de localisation : OK.
- Parité YouTube : OK, **364 clés / 15 catalogues**.
- `git diff --check` : OK.
- Smoke test du runner commun avec une toolchain factice : six logs et `overall=PASS` en succès ; en échec simulé de `YouTubeMusicKit` avec code 7, retour global 1, échec consigné et `TwitchKit` tout de même exécuté. Ce smoke test ne remplace pas les tests Swift.
- `actionlint`, `shellcheck`, les CLI Bitrise/Codemagic et la validation du schema Codemagic ne sont pas disponibles.

### Preuves historiques, non applicables au HEAD actuel

- GitHub Actions `3705e9b` : six suites vertes ; 196 tests EnglobeDCore, 162 YouTubeKit, 193 YouTubeMusicKit, 66 StremioKit, 103 IPTVKit Swift Testing plus 4 XCTest, 30 TwitchKit.
- Bitrise documenté `7690411` : six suites vertes ; 214 EnglobeDCore, 162 YouTubeKit, 193 YouTubeMusicKit, 96 StremioKit, 122 IPTVKit Swift Testing plus 4 XCTest, 30 TwitchKit.
- Codemagic : aucun résultat de run accessible pendant l’audit.

## 11. Artefacts produits

### Pendant l’audit

Aucun nouvel IPA n’a été produit. Seul l’artifact GitHub historique `EnglobeD-tvOS-ipa` du run `52404510350` a été téléchargé pour inspection, hors du dépôt. Il contenait uniquement `EnglobeD.ipa`, sans manifeste SHA-256 ni rapports séparés.

### Configurés par les modifications locales, mais non produits

| Plateforme | Artefacts attendus |
|---|---|
| GitHub Actions | `EnglobeD-tvOS-ipa` : IPA, `.ipa.sha256`, manifeste, `version.txt` ; `EnglobeD-tvOS-test-reports` : six logs et `summary.txt`, y compris après échec des tests |
| Bitrise | `EnglobeD-unsigned.zip` : IPA, SHA-256, manifeste, version et `test-reports/` ; logs conservés par Bitrise |
| Codemagic | IPA séparé ; SHA-256, manifeste, version et rapports dans les artifacts ; logs conservés par Codemagic |

## 12. SHA-256 des IPA

- **GitHub Actions historique**, run `52404510350`, SHA source `3705e9bed3615810ff7aa6259b0468f13abfbd0f` :
  - fichier : `EnglobeD.ipa` ;
  - taille : `20 096 844` octets ;
  - SHA-256 : `48ede8bf1cce37bc75838a1b65fbb2b9b783cc1c938fd91bb3ec542985e50b58` ;
  - version : `0.1.0 (336)` ;
  - bundle ID : `com.englobed.tv` ;
  - SDK : `appletvos26.2`, `MinimumOSVersion=18.0`.
- **HEAD actuel `e725d78` :** aucun IPA, donc aucun SHA-256.
- **Bitrise :** aucun hash de l’artifact historique n’est consigné et l’artifact nécessite une authentification.
- **Codemagic :** aucun IPA accessible.
- **Modifications locales :** aucun IPA généré, donc aucun hash à déclarer.

Aucune comparaison de hash entre plateformes n’est donc possible pour le HEAD actuel.

## 13. Différences entre plateformes

| Critère | GitHub Actions | Bitrise | Codemagic |
|---|---|---|---|
| Déclenchement | Manuel, branche choisie dans GitHub | Manuel à confirmer dans le service | Manuel, branche choisie dans Codemagic |
| Runner | `xcode-27` | Stack Bitrise non fixée dans le YAML | `mac_mini_m2` |
| Xcode | Stable 27+ sélectionné et contrôlé | Affiché ; 27.3 dans la preuve historique | `27.2` épinglé |
| Tests après modification | Six via script commun | Six via script commun | Six via script commun |
| Localisation | Oui | Oui | Ajoutée localement |
| Artifact principal | IPA direct | ZIP contenant l’IPA | IPA direct |
| Preuves | Artifacts séparés IPA/rapports | Dans le ZIP + logs Bitrise | Artifacts + logs Codemagic |
| Secrets app | Optionnels, avertissements du script | Non déclarés dans le YAML, avertissements du script | Groupe `englobed` requis par le YAML |
| Signature Apple ajoutée | Non | Non | Non |

Une différence de SHA-256 entre deux IPA ne sera pas nécessairement une erreur : Xcode, SDK, Swift, dépendances transitives, horodatages ZIP, signature ad hoc et secrets injectés peuvent modifier les octets. La comparaison devra porter sur le commit, le manifeste, le bundle ID, les versions, les entitlements, l’architecture, les packages résolus et le contenu de `Payload/`, pas uniquement sur le nom ou le hash.

## 14. État Git final

- État initial réel : branche `main`, HEAD et `origin/main` à `e725d78870801021476467b602798702f17c9882`, **0 fichier suivi modifié et 0 non suivi**.
- La référence historique de 25 fichiers modifiés/14 non suivis ne correspond donc pas à cet environnement.
- Le SHA de diff historique `86ba4eb92d8548dffda209d50d9b8d0406b420d8d963c032c4d077fd6dda77a8` n’est pas un objet présent dans ce clone.
- État final attendu après ce rapport : cinq fichiers suivis modifiés (`.github/workflows/build-ipa.yml`, `README.md`, `bitrise.yml`, `codemagic.yaml`, `scripts/make-ipa.sh`) et deux fichiers non suivis (`scripts/test-packages.sh`, `ENGLOBED_MULTIPLATFORM_IPA_REPORT.md`).
- Aucun changement utilisateur préexistant n’a été écrasé et aucun fichier n’a été supprimé ; l’arbre était propre au départ.
- Aucun commit, push, checkout, reset, rebase, stash, tag ou changement de branche.
- Circuit breaker inchangé ; P1-02 non ouvert.

## 15. Risques résiduels

1. **Validation d’exécution absente :** les modifications locales n’ont pas été compilées sur macOS. Un run manuel autorisé est requis sur chacune des trois plateformes avec le même SHA.
2. **Services non audités :** les réglages effectifs Bitrise/Codemagic, les branches, stacks, groupes de secrets et artifacts ne sont pas accessibles ici.
3. **Signulous non validé :** l’upload, la re-signature de l’app et du Top Shelf, le provisioning de l’app group et l’installation sur Apple TV restent à prouver pour chaque environnement.
4. **Terme « non signé » ambigu :** l’IPA est compilé sans signature Apple puis signé ad hoc. Supprimer cette signature sans test Signulous pourrait faire perdre les entitlements.
5. **Dépendances flottantes :** l’absence de `Package.resolved` laisse des dépendances transitives non reproductibles ; le manifeste signalera leur état mais ne les fige pas.
6. **Xcode Bitrise non épinglé :** une stack trop ancienne peut casser le build tvOS 26.6 ; la version doit être vérifiée dans chaque run.
7. **Secrets dans l’IPA :** les clés Twitch/TMDB sont présentes dans `Info.plist` lorsqu’elles sont injectées. Leurs valeurs n’ont pas été affichées pendant l’audit. Les artifacts et logs doivent rester à accès restreint.
8. **Bundle ID personnalisé :** il peut nécessiter un profil Signulous et un app group différents ; seule la valeur par défaut est couverte par les configurations actuelles.
9. **Comparabilité des IPA :** les hashs ne seront comparables qu’après analyse du contenu et des toolchains ; une différence seule ne permettra pas de conclure à une régression.
10. **Validation statique limitée :** l’absence d’`actionlint`, de `shellcheck` et du schema Codemagic laisse une validation syntaxique/outillage complémentaire à faire avant livraison.

## 16. Addendum C3-B.3 — 31 décembre 2026

- **Aucun nouveau build IPA n'a été généré pour C3-B.3.** Les sections 1 à 15 de ce rapport restent la photographie figée de l'audit du SHA `e725d78870801021476467b602798702f17c9882` ; elles ne décrivent pas la branche C3-B.3.
- **Branche concernée :** `vibe/c3-b3-circuit-breaker-0a7fcd`, créée depuis `main` @ `7d36b42c7b80bef3601e4b9feff0a6786919a2b1`, **non commitée et non poussée à date** (autorisation utilisateur requise). Aucun run Bitrise, GitHub Actions ou Codemagic n'a été déclenché sur cette branche ; aucun SHA-256 d'IPA, aucune version Xcode/Swift/SDK tvOS et aucun manifeste toolchain ne sont donc consignés ici pour C3-B.3.
- **Contenu de la branche :** remédiation du circuit breaker IPTV (P1-1/P1-2/P1-3/P2 + génération de reset) — modifications Swift dans `Packages/IPTVKit` et `TV/Sources`, tests IPTVKit migrés. Aucun changement de workflow CI, de signature, de provisioning ou de fonctionnement Signulous.
- **Statuts :** `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN`. La distinction IPA généré / IPA signé / IPA accepté par Signulous / application installée / application testée sur Apple TV reste entièrement à établir pour cette branche. Preuves et protocole de validation : `docs/validation.md` (section C3-B.3) et `docs/audits/C3-B.3_IMPLEMENTATION_REPORT.md`.
