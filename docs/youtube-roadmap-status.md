# État de la roadmap YouTube / YouTube Music

## Cadre de livraison

- Branche d’intégration : `vibe/music-nutube-lots-f2af69`.
- PR existante : [#49](https://github.com/Helky-1/Englobed/pull/49), conservée en draft.
- Les lots 1 à 6 sont implémentés statiquement et commités. Leur code et leurs tests n’ont pas été compilés dans l’environnement Linux : `swift`, `xcodebuild` et `xcodegen` sont absents.
- Les téléchargements sont **exclus par décision produit**. Ils ne doivent pas être réintroduits dans les lots restants.
- La CI n’a pas été lancée ni surveillée. Le workflow `build-ipa.yml` est manuel (`workflow_dispatch`) ; son déclenchement et la recette Apple TV restent à la charge de l’utilisateur.

## État par lot

| Lot | État | Périmètre et limite |
| --- | --- | --- |
| 1–2 | Implémenté statiquement | Socle YouTube/Music, identités d’occurence, progression et durcissement du chargement/lecture. Les tests Swift restent à exécuter sur macOS. |
| 3 | Implémenté statiquement — `d99ab9b` | File Music persistée en schéma 5, shuffle, répétition Off/All/One, vitesse et qualité indépendantes, sleep timer et restauration par `queueEntryID`. |
| 4 | Implémenté statiquement — `ec8cce3` | Schéma 6, playlists locales bornées, bibliothèque et mini-player dans les couvertures `PlayFlow`. |
| 5 | Implémenté statiquement — `66b2f21` | Schéma 7, continuations radio bornées, dédoublonnage et prefetch Music opt-in avec annulation par génération/occurrence. |
| 6 | Implémenté statiquement — `751267b` | Recherche manuelle LrcLib, cache borné des paroles et offset ±120 s. Le mapping audio↔clip reste conditionné à un spike AetherEngine/Apple TV. |
| 7 | **Bloqué** | Les endpoints et comportements device nécessaires ne sont pas validés. Ne pas déclarer livrés le player Shorts vertical, les onglets chaîne complets, les commentaires/chapitres YouTube, le chat, les storyboards, la 4K/HDR, SponsorBlock intégré ou DeArrow. |
| 8 | Livré — mode invité uniquement | Le mode invité YouTube existant est exposé dans `GuestMainView`, avec retour Stremio et deep links. Aucun provider OAuth n’existe : le protocole d’autorisation seul ne constitue pas une connexion OAuth. Aucun WebDAV, Navidrome, Last.fm, Jellyfin, Party Mode ou autre connecteur n’a été ajouté. |
| 9 | **Bloqué** | Audio-only uniquement après validation du moteur. Les préférences existantes ne prouvent ni égaliseur, ni normalisation, ni skip-silence, ni gapless/crossfade. Aucun téléchargement. |
| 10 | **Partiel — points 1–2 du socle 10A uniquement** | Commit `0fa7b6c` : filtrage défensif de renderers et décisions SponsorBlock pures, avec fixtures. Aucun parsing/player intégré, aucun appel réseau, aucun réglage SponsorBlock/DeArrow et aucun cache TTL/LRU, prefetch coalescé supplémentaire ou recovery qualité ajouté. |

## Lot 10A : ce qui existe réellement

- `Packages/YouTubeKit/Sources/YouTubeKit/YouTubeRendererFilterPolicy.swift` filtre récursivement les clés publicitaires/promotionnelles listées, avec une profondeur bornée. Cette politique n’est pas encore branchée sur `YouTubeDiscoveryClient` ou les parseurs.
- `Packages/YouTubeKit/Sources/YouTubeKit/SponsorBlockPolicy.swift` modélise les catégories, les modes off/manuel/automatique et les décisions `.none`, `.showToast` et `.skip`. Il gère les bornes, segments invalides, exclusions, seeks et segments proches de la fin.
- `Packages/YouTubeKit/Tests/YouTubeKitTests/SponsorBlockPolicyTests.swift` contient des fixtures hermétiques pour ces politiques. Les tests sont écrits, **pas exécutés**.
- 10B (client SponsorBlock/DeArrow, réglages et adaptation AetherEngine), 10C (caches, prefetch et qualité mesurés) et le volet caches/recovery de 10A restent à implémenter. Aucune garantie « zéro pub », aucun contournement BotGuard/PO-token, proxy, VPN, tunnel, telemetry ou soumission de segments.

Le détail du périmètre et les gates sont dans [`youtube-smarttube-optimizations.md`](youtube-smarttube-optimizations.md).

## Vérifications locales

Les contrôles suivants ont été exécutés avec succès sur l’arbre de travail :

```bash
python3 scripts/localization/build.py --check-youtube
python3 -m json.tool scripts/localization/tv-strings.json >/dev/null
git -c core.whitespace=cr-at-eol diff --check
```

Résultat de localisation : **272 clés YouTube dans 15 catalogues**. Les liens relatifs Markdown et le caractère manuel du workflow ont également été vérifiés.

Les commandes Swift/Xcode suivantes n’ont pas pu être exécutées dans cet environnement et doivent être lancées sur un poste macOS équipé :

```bash
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
swift test --package-path Packages/EnglobeDCore
xcodegen generate
scripts/make-ipa.sh
```

## Recette restante

- Exécuter les six suites de packages, générer le projet et builder l’IPA sur macOS.
- Déclencher manuellement le workflow, puis installer et tester sur Apple TV.
- Vérifier migrations/redémarrages, focus Siri Remote, VoiceOver, Reduce Motion, arrière-plan, retry et absorption des erreurs réseau.
- Mesurer les endpoints, la qualité, le prefetch, la mémoire et le moteur AetherEngine avant de lever les blocages des lots 7, 9 et 10B/10C.
- Ne cocher aucune fonctionnalité comme validée sur device sur la seule base des fixtures ou de la relecture statique.
