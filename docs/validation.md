# Validation et critères de livraison

Cette fiche est la **source de vérité datée** pour les preuves de validation. Une fonctionnalité présente dans `main` n’est ni automatiquement compilée sur la révision courante, ni recettée sur Apple TV.

## Référentiel de l’audit documentaire

- Date : **23 décembre 2026**.
- Base inspectée : `main` au commit `cd5cfa146bd31c1c4404397b361e29030bcab724`.
- La revue documentaire ne modifie pas le code produit et ne peut pas établir une validation Swift, Xcode ou Apple TV.

## Définitions des statuts

| Statut | Signification |
| --- | --- |
| **Mergé** | Le code est présent dans `main`. Cela ne prouve ni compilation, ni tests, ni comportement device sur la révision courante. |
| **CI validée** | Le workflow GitHub Actions réussit sur le **SHA exact** à livrer, avec les six suites de tests et le build IPA. |
| **Recetté Apple TV** | La checklist device correspondante est exécutée et ses résultats sont consignés. Des fixtures ou une revue statique ne suffisent pas. |
| **Partiel / bloqué** | Une partie du périmètre est absente ou dépend d’une mesure, d’une décision produit ou d’une validation moteur encore ouverte. |

## Revue de travail du 24 décembre 2026 — Design System et focus

- Branche : `vibe/tvos-dark-glass-focus-00d561`, dérivant de `8941a20106cfe877b47761a0b333c24d2604eae4`.
- Statut : **travail non mergé** ; les six suites, l’IPA et la recette Apple TV doivent être rejoués sur le SHA final.
- Périmètre : tokens `EnglobedTheme`, focus Music, onglets inactifs, safe areas YouTube/Music et restaurations après suppression. Aucun fichier Twitch ou Stremio modifié.
- Contrôles locaux réussis : parité YouTube **272 clés / 15 catalogues**, JSON des traductions valide et `git diff --check`.
- Tests ajoutés : restauration du focus mini-lecteur/Now Playing et choix du voisin après suppression Watch Later/playlists. **Non exécutés localement**, `swift` étant absent.
- Génération Xcode et build IPA local : **non exécutés**, `xcodegen` et `xcodebuild` étant absents.
- La [CI 51462864180](https://github.com/Helky-1/Englobed/actions/runs/51462864180) est verte sur le SHA de base `8941a20` ; elle ne couvre pas les changements de cette branche.
- Recette device requise : rail/top bar, changement d’onglet pendant radio/paroles, squelette vers contenu, ouverture/fermeture du mini-lecteur depuis grille et depuis lui-même, transition automatique de titre, suppressions Watch Later/playlists, Reduce Motion/Transparency, VoiceOver et overscan projecteur.

## État constaté lors de l’audit du 23 décembre 2026

| Contrôle | Résultat constaté | Portée et limite |
| --- | --- | --- |
| Parité de localisation YouTube | **Réussie** : 272 clés, 15 catalogues | Commande rejouée sur la base `cd5cfa1` |
| JSON des traductions | **Valide** | `scripts/localization/tv-strings.json` |
| Tests Swift locaux | **Non exécutés** | `swift` est absent de l’environnement Linux ; cela ne constitue pas un échec des tests |
| Génération Xcode et build IPA local | **Non exécutés** | `xcodegen` et `xcodebuild` sont absents |
| Dernier succès GitHub Actions consulté | [Run 51389484084](https://github.com/Helky-1/Englobed/actions/runs/51389484084), SHA `f73fd2395086c0da5d1b1bb322e34129dcd56422` | Les six suites et l’IPA ont réussi sur ce SHA historique ; ce succès ne couvre pas les commits postérieurs |
| Révision `cd5cfa1` | **CI et recette Apple TV à rejouer** | Aucun succès CI postérieur à `f73fd23` n’avait été publié au moment de l’audit |
| Apple TV | **Aucune recette courante consignée** | Les anciennes checklists restent à exécuter sur la révision à livrer |

## Commandes de référence

À exécuter depuis la racine du dépôt, sur un poste disposant de la toolchain du projet :

```bash
swift test --package-path Packages/EnglobeDCore
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit

python3 scripts/localization/build.py --check-youtube
python3 -m json.tool scripts/localization/tv-strings.json >/dev/null
git -c core.whitespace=cr-at-eol diff --check

xcodegen generate
bash scripts/make-ipa.sh
```

`bash scripts/make-ipa.sh` est la forme portable dans ce dépôt : le fichier n’a pas le bit exécutable. La CI GitHub Actions utilise déjà cette forme ; Codemagic rend le script exécutable avant de l’appeler.

Le workflow GitHub Actions `Build IPA` est manuel (`workflow_dispatch`). Codemagic est une voie alternative, mais sa configuration actuelle ne lance que les suites EnglobeDCore, YouTubeKit, StremioKit et IPTVKit : elle ne remplace pas les six suites ci-dessus.

## Gate de livraison produit

Avant de déclarer une révision **CI validée** puis **recettée Apple TV** :

1. Exécuter les six suites, les contrôles de localisation et le build IPA sur le SHA exact, puis conserver les liens ou journaux de résultat.
2. Vérifier les migrations locales v1 à v7, leur idempotence après deux redémarrages, les limites et l’absence de données techniques ou de secrets dans les snapshots.
3. Recetter les parcours YouTube et YouTube Music : résolution et expiration des URLs, qualité, pistes, DVR, file et doublons d’occurrences, playlists, mini-lecteur, « En lecture », arrière-plan, paroles, radio bornée et prefetch.
4. Vérifier le périmètre réel du mini-lecteur : shell et couvertures `PlayFlow` équipées de `musicMiniPlayerOverlay()` ; ne pas le déclarer visible sur toutes les feuilles.
5. Exécuter les smoke tests Stremio, IPTV, Twitch et AetherEngine, puis le focus Siri Remote, VoiceOver, Reduce Motion, Mode Allégé et les 15 catalogues.
6. Ne cocher une fonctionnalité que sur la base d’un résultat observable. À défaut, conserver le statut **mergé**, **partiel** ou **bloqué** et documenter le blocage.

## Maintenance de la documentation

Tout changement de comportement ou de preuve de validation doit mettre à jour, selon le cas :

- le [README racine](../README.md) pour la vision et le périmètre produit ;
- cette fiche pour les résultats datés ;
- [la roadmap YouTube](youtube-roadmap-status.md) pour l’état par capacité ;
- le guide fonctionnel et le README du package concernés ;
- [l’index documentation](README.md) si un document est ajouté, déplacé ou archivé.

Les fiches de lots sont des **archives historiques** : elles ne doivent pas être utilisées comme preuve de l’état courant.
