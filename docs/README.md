# Documentation EnglobeD

EnglobeD est une application **Apple TV native SwiftUI, tvOS 26.6+**, dont le périmètre courant est **Stremio + IPTV + Twitch + YouTube + YouTube Music**, avec lecture AetherEngine et skip IntroDB optionnel. Jellyfin, Party, MultiView, VOD Xtream, catch-up, favoris IPTV et Trakt restent hors scope.

## Sources de vérité

| Besoin | Document |
| --- | --- |
| Vision produit, périmètre, architecture, build et limites | [README racine](../README.md) |
| Index et règles de maintenance documentaires | Présent fichier |
| Preuves CI, commandes et critères de recette Apple TV | [Validation et critères de livraison](validation.md) |
| Résolution Twitch exclusivement via proxys, arbitrages et validations différées | [Twitch — proxy-only](audits/twitch-proxy-only.md) — `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN`, RP-31 ouvert |
| Cible tvOS 26.6, tokens, palette et règles Liquid Glass courantes | [Design System — fondations](design-system-foundation.md) |
| Composants, consommateurs, surfaces verre et dette restante | [Design System — cartographie](design-system-components.md) |
| Correspondances DS-2, suppressions, arbitrages et recette différée | [Design System — convergence DS-2](audits/design-system-convergence.md) |
| Audit statique du Shell, corrections par lot et recette Apple TV | [Phase 2A — stabilisation du Shell](audits/phase-2a-shell-stabilization.md) |
| Propriété et cycle de vie des leases IPTV, matrice et validations différées | [LOT 4.5-C6-R6 — leases IPTV](audits/lot-4-5-c6-r6-iptv-leases.md) — `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN`, RP-29/P1-3 ouvert |
| Corrections VoiceOver ciblées, preuves statiques et validations restantes | [LOT 4.8 — accessibilité](audits/lot-4-8-accessibilite.md) — `IMPLEMENTATION_PARTIAL`, les preuves d’exécution restant dans [validation](validation.md) |
| Nettoyage fonctionnel Stremio ST-014 et fiabilisation du cache IntroDB ST-035 | [Phase 2C lot 2C-3](audits/stremio-phase-2c-lot-cleanup.md) |
| État par capacité et priorités YouTube / YouTube Music | [Roadmap YouTube](youtube-roadmap-status.md) |
| Décisions produit Now Playing / mini-lecteur Music et découpage LOT 4.7-2 (1er janv. 2027, finding NP-01 corrigé par le LOT 4.7-2-A-R) | [Roadmap YouTube](youtube-roadmap-status.md) § « LOT 4.7 — 1er janvier 2027 » et [Roadmap technique](EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md) § LOT 4.7 |
| Contraintes des agents | [Guide agent](../CLAUDE.md) et [règles Cursor](../.cursor/rules/) |

**Règle de lecture :** « mergé » décrit la présence du code dans `main`, pas sa validation. Les mesures réseau sont datées et les fiches de lots sont des archives. Pour savoir si une révision est compilée, testée ou recettée, consulter [validation.md](validation.md).

## Guides fonctionnels courants

| Domaine | Document |
| --- | --- |
| Navigateur YouTube invité, deep links, parsing et lecture | [YouTube — navigateur et link player](youtube-link-player.md) |
| Analyse historique Legacy/Roadmap, convergence statique et recette restante | [Analyse du double chemin](youtube-dual-path-analysis.md) et [plan de convergence](audits/youtube-convergence-plan.md) |
| YouTube Music, file, playlists, mini-lecteur, arrière-plan et paroles | [YouTube Music — mode invité](youtube-music.md) |
| Snapshot local **schéma 9**, migrations, filtres de contenu, limites et confidentialité | [Données locales YouTube / YouTube Music](youtube-local-data.md) |
| Clients de lecture, secours, qualité et diagnostic | [Lecture YouTube — clients et qualité](youtube-playback-clients.md) |
| État livré, partiel, bloqué et priorités produit | [Roadmap YouTube / YouTube Music](youtube-roadmap-status.md) |
| Proposition d’optimisations SmartTubeIOS et socle 10A | [Optimisations et réduction des publicités](youtube-smarttube-optimizations.md) |

Les sondes et chiffres de `youtube-playback-clients.md` décrivent leurs dates et vidéos de test ; ils ne constituent ni une mesure de couverture générale ni une validation AetherEngine sur Apple TV.

## Refonte graphique (chantiers R0 → R13)

Les fiches R0–R13 et les audits datés sont des **archives historiques**. La cible et les règles courantes sont définies par [Design System — fondations tvOS 26.6](design-system-foundation.md) ; leurs anciennes mentions de tvOS 18 ou de fallbacks ne doivent pas être suivies pour un nouveau lot.

| Besoin | Document |
| --- | --- |
| Prompt directeur de la refonte (à relire au début de chaque lot) | [Refonte — prompt directeur](refonte-prompt.md) |
| Captures de référence « avant » à prendre sur Apple TV | [Refonte — captures avant](refonte-captures-avant.md) |
| R1 — synthèse des écarts T1–T25 écran par écran et arbitrages produit | [Refonte R1 — audit](refonte-audit-r1.md) |
| R1 — rattachement des 320 fichiers Swift aux lots | [Refonte R1 — fichiers](refonte-audit-r1-fichiers.md) |
| R1 — 22 ButtonStyle et leurs 214 usages | [Refonte R1 — styles](refonte-audit-r1-styles.md) |
| R1 — textes sous 23 pt, icônes et Dynamic Type | [Refonte R1 — textes](refonte-audit-r1-textes.md) |
| R1 — couleurs RGB/hex et couleurs standard codées en dur | [Refonte R1 — couleurs](refonte-audit-r1-couleurs.md) |
| R1 — tailles et métriques de layout codées en dur | [Refonte R1 — layout](refonte-audit-r1-layout.md) |
| R2 — fondations, composants, verre et recette device | [Refonte R2 — fondations](refonte-r2.md) |
| R3 — sidebar système, paths, focus et safe areas | [Refonte R3 — navigation](refonte-r3.md) |
| R4 — Stremio, recherche, fiche et choix de version | [Refonte R4 — écrans Stremio](refonte-r4.md) |
| R5 — accueil, recherche, fiches et collections YouTube | [Refonte R5 — YouTube](refonte-r5.md) |
| R6 — accueil, collections, lecture, file et mini-lecteur Music | [Refonte R6 — YouTube Music](refonte-r6.md) |
| R7 — habillage du lecteur VOD, direct, DVR, YouTube et Twitch | [Refonte R7 — Lecteur vidéo](refonte-r7.md) |
| R8 — Direct IPTV, guide, zapping et navigateur de chaînes | [Refonte R8 — IPTV](refonte-r8.md) |
| R9 — parcours, cartes, liaison, chat et publicité Twitch | [Refonte R9 — Twitch](refonte-r9.md) |
| R10 — réglages, connexions, liaisons, diagnostic et Top Shelf | [Refonte R10 — Réglages et annexes](refonte-r10.md) |
| R11 — suppression des interfaces legacy et audit de conformité (sous-lot) | [Refonte R11 — nettoyage et conformité](refonte-r11.md) |
| R12 — nettoyages sûrs : styles remplacés morts et clés orphelines | [Refonte R12 — nettoyages sûrs](refonte-r12.md) |
| R13 — design system YouTube/Music, tranche 1 (jetons, mergée sur `main` à `cc90a57`, CI verte, recette device ouverte) | [Refonte R13 — design system media](refonte-r13.md) |
| R13 — tranche 2A, jetons de layout et icônes (intégrée sur `main` avec les correctifs récents préservés, CI du merge et recette device à faire) | [Refonte R13 — tranche 2A](refonte-r13-tranche2a.md) |
| Preuves CI et recette datées de chaque lot de refonte | [Validation et critères de livraison](validation.md) |

## Packages

- [AetherEngineFeatures](../Packages/AetherEngineFeatures/README.md) et [AetherEngineHeights](../Packages/AetherEngineHeights/README.md) — wrappers du lecteur et traits de build.
- [EnglobeDCore](../Packages/EnglobeDCore/README.md) — logique pure partagée, pairing, IntroDB, live et performance.
- [StremioKit](../Packages/StremioKit/README.md) — API Stremio, bibliothèque et classification des liens YouTube.
- [IPTVKit](../Packages/IPTVKit/README.md) — Xtream, M3U, XMLTV, catalogues indexés et anti-ban.
- [TwitchKit](../Packages/TwitchKit/README.md) — Helix, Device Flow, HLS et chat IRC.
- [YouTubeKit](../Packages/YouTubeKit/README.md) — discovery InnerTube, résolution de flux et politiques pures.
- [YouTubeMusicKit](../Packages/YouTubeMusicKit/README.md) — navigation Music, file, playlists, données locales et LrcLib.
- [Fixtures YouTubeMusicKit](../Packages/YouTubeMusicKit/Tests/YouTubeMusicKitTests/Fixtures/README.md) — provenance et assainissement des réponses de test.

## Archives historiques

Ces documents conservent le contexte de passes déjà mergées. Leurs numéros de schéma, périmètres et statuts décrivent **leur moment de rédaction**, pas la révision courante.

| Archive | Passe concernée |
| --- | --- |
| [Lot 6 — lecture YouTube avancée](youtube-lot6.md) | PR #40, préférences de lecture et schéma 3 de l’époque |
| [Lot 7 — gestionnaire de file Music](youtube-lot7.md) | PR #41, première passe du gestionnaire de file |
| [Lot 7 — mini-lecteur et « En lecture »](youtube-lot7-now-playing.md) | PR #42, première passe du mini-lecteur |
| [Lot 6 — paroles avancées](youtube-lot6-lyrics.md) | Passe LrcLib distincte, dont la numérotation réutilise « lot 6 » |

La [roadmap](youtube-roadmap-status.md) lève l’ambiguïté de numérotation et donne l’état actuel par capacité.

## Autres ressources

- Captures d’écran Apple TV : [`screenshots/`](screenshots/).
- [Diagnostic Stremio watched](../scripts/dev/diagnose-stremio-watched.ps1) — compare le bitfield local `state.watched` aux épisodes Cinemeta ; les identifiants ne sont envoyés qu’à api.strem.io / Cinemeta.
- Performances IPTV : [règle dédiée](../.cursor/rules/englobed-iptv-perf.mdc).

## Maintenance

1. Décrire le comportement réel du code, sans transformer une intention ou une fixture en fonctionnalité livrée.
2. Séparer **état courant**, **preuve datée**, **proposition** et **archive**.
3. Mettre à jour le README racine, la validation, la roadmap et les guides concernés lors d’un changement produit.
4. Vérifier les liens relatifs, les commandes et `git -c core.whitespace=cr-at-eol diff --check`.
5. Ne jamais documenter ni committer de token, cookie, credential, URL signée ou donnée personnelle.
