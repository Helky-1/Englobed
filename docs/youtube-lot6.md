# Archive — lot 6 historique, lecture YouTube avancée

> **Archive de la PR #40, mergée le 23 décembre 2026.** Cette fiche conserve le périmètre et les preuves de sa passe, notamment le schéma 3 de l’époque. Elle ne décrit plus `main` : le schéma courant est **7**, les fonctionnalités Music ont évolué et la PR #49 est mergée. Pour l’état actuel, consulter [le link player](youtube-link-player.md), [les données locales](youtube-local-data.md), [la roadmap](youtube-roadmap-status.md) et [la validation](validation.md).

## Statut de la passe historique

Cette passe a livré un **périmètre partiel**, sur la branche `vibe/youtube-advanced-lot6-9106ee`, sans sonde réseau YouTube et sans nouvelle dépendance. Le code et les tests ont été relus statiquement, mais **la compilation, les tests Swift, le build IPA et les comportements sur Apple TV n’ont pas été exécutés dans l’environnement Linux de développement de cette passe**. Les constats ci-dessous sont historiques et ne constituent pas une validation de la révision courante.

## Périmètre écrit dans cette passe

- **Schéma local 3** : ajout de préférences de lecture YouTube allowlistées, avec conservation des snapshots v1/v2 pour migration et retour arrière. Les valeurs par défaut conservent le comportement précédent : vitesse 1×, aucune piste explicite et DVR désactivé.
- **Vitesse YouTube** : choix de 0,25× à 2× pour les vidéos YouTube avancées hors direct. Le choix agit par `AetherEngine.setRate` et est persisté localement. Le code source AetherEngine 7.85.0 inspecté limite le taux avant fiable à 2× pour une vidéo et conserve le pitch avec `TimeDomain` ; le rendu et le pitch restent à écouter sur Apple TV.
- **Pistes audio et sous-titres YouTube** : préférence stable indépendante des index éphémères du moteur, restauration après chargement et repli localisé si la piste n’existe plus. « Automatique » efface le choix explicite. L’ID de sous-titre persisté est dérivé de la langue, du type et de la traduction ; l’ID brut de la piste, son URL et l’index moteur ne sont pas persistés. Le choix audio est masqué sur les routes où AetherEngine ignore `selectAudioTrack` (`remoteBypass` et certains VOD séquentiels), sans appliquer ni réécrire la préférence sur ces routes.
- **DVR YouTube optionnel** : Désactivé, 5 min ou 15 min, uniquement pour les directs YouTube avancés. La timeline n’apparaît que si AetherEngine publie une vraie `seekableLiveRange` utilisable. Les seeks sont bornés à cette plage et « Retour au direct » utilise `seekToLiveEdge`. La fenêtre effective peut être plus courte que le réglage selon le stockage et le pipeline ; elle n’est pas inventée par l’interface.
- **Fiche vidéo existante** : description repliable/dépliable, action chaîne à partir des métadonnées déjà résolues, états de chargement/erreur/Réessayer pour les détails. L’action chaîne du lecteur ferme celui-ci avant d’ouvrir la collection existante.

Ces chemins sont exclusifs à YouTube hors Music et hors bande-annonce. Ils ne changent pas volontairement les règles Stremio, IPTV, Twitch ou YouTube Music ; cette absence d’effet de bord reste à vérifier par les smoke tests.

## Reporté ou non livré dans cette passe

- **4K/HDR** : reporté par décision produit ; plafond existant de 1080p conservé, aucun bouton ou indicateur 1440p/2160p/HDR ajouté.
- **SponsorBlock intégré** : reporté par décision produit/privacy ; aucun service tiers, requête, segment ou faux saut. Le lot 10A ajoute seulement une politique pure non intégrée, sans changer ce statut.
- **Chapitres YouTube**, **feed Shorts vertical**, **chat des directs** et **onglets chaîne complets Vidéos/Shorts/Directs/Playlists** : non livrés, car leurs formes InnerTube réelles n’ont pas été validées sans autorisation de sonde. Aucun faux contenu n’est simulé.
- Lots 7 et 8, import téléphone/QR, compte Google/OAuth, commentaires, likes, synchronisation cloud et télémétrie : toujours hors scope.

## Données et confidentialité

Le snapshot v3 ajoute uniquement `playbackPreferences` : vitesse, fenêtre DVR, état explicite des sous-titres et préférences de pistes bornées. Les préférences audio utilisent langue, codec, canaux et dispositions ; les sous-titres utilisent langue, type, traduction et nom de piste borné. Les écritures restent sérialisées par le repository acteur, validées, atomiques et relues avant le marqueur de version.

Ne sont jamais ajoutés aux nouvelles données persistées : URL de flux ou de sous-titre, URL signée, manifeste, en-tête, token, cookie, credential, `visitorData`, `PlayRequest`, `MediaSource`, index moteur, diagnostic brut ou message de chat. Les nouveaux journaux sont génériques et ne contiennent ni video ID, titre, requête, piste ou URL.

## Vérifications réellement exécutées ici

```bash
python3 scripts/localization/build.py --sync-youtube
python3 scripts/localization/build.py --check-youtube
python3 -m json.tool scripts/localization/tv-strings.json
git -c core.whitespace=cr-at-eol diff --check
```

Résultat : synchronisation de **232 clés YouTube dans les 15 catalogues**, parité OK, JSON valide et `diff --check` sans erreur.

Les commandes suivantes ont chacune retourné **exit 127 — `swift: command not found`** ; elles n’ont exécuté aucun test :

```bash
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
swift test --package-path Packages/EnglobeDCore
```

`xcodegen generate` et `scripts/make-ipa.sh` n’ont pas été exécutés : hôte Linux, `xcodegen`, Swift et Xcode absents. Les permissions du script IPA n’ont pas été modifiées. Aucune requête YouTube réelle, mesure réseau ou campagne de charge n’a été lancée pour ce lot.

## Recette macOS préalable

Sur un poste macOS avec la toolchain du projet :

```bash
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
swift test --package-path Packages/EnglobeDCore
python3 scripts/localization/build.py --sync-youtube
python3 scripts/localization/build.py --check-youtube
git -c core.whitespace=cr-at-eol diff --check
xcodegen generate
scripts/make-ipa.sh
```

Consigner les commandes et erreurs exactes. Ne pas modifier silencieusement les permissions du script IPA. Tant que ces commandes et la recette device ne sont pas exécutées, le statut reste « implémenté statiquement, non validé ».

## Checklist Apple TV obligatoire

### 1. Migration et retour arrière

- [ ] Partir de `main`/`eefeb1e` avec des données réelles des lots 4 et 5 sur un appareil de test, installer cette IPA, puis effectuer **deux redémarrages**.
- [ ] Vérifier la conservation des réglages, récents, progressions, favoris, file Music, abonnements, historique, Watch Later et recherches, sans doublon ni perte d’ordre injustifiée.
- [ ] Vérifier séparément les migrations v1 → v3 et v2 → v3, leur idempotence au second lancement et la conservation de `snapshot-v1.json` / `snapshot-v2.json`.
- [ ] Sur une copie de test, provoquer un échec d’écriture/relecture ou de marqueur : l’ancien snapshot doit rester lisible et aucun marqueur v3 ne doit précéder une écriture relue valide.
- [ ] Vérifier le retour à l’IPA du lot 5 avec ses snapshots conservés ; les nouvelles préférences v3 ne doivent pas être réinjectées silencieusement dans la v2.

### 2. Vitesse

- [ ] Constater 1× par défaut après migration, puis tester chaque vitesse de 0,25× à 2× à la Siri Remote et avec VoiceOver.
- [ ] Vérifier que le choix agit réellement sur AetherEngine, que le pitch reste acceptable et qu’il persiste entre vidéos et après redémarrage.
- [ ] Vérifier l’absence du réglage de vitesse sur les directs et l’absence de changement de comportement pour Music, Stremio, IPTV et Twitch.

### 3. Audio et sous-titres

- [ ] Sélectionner des pistes audio/sous-titres, changer de vidéo puis redémarrer : restauration par langue/type et non par ancien index de tableau.
- [ ] Retirer ou rendre indisponible la piste mémorisée : afficher le repli localisé, conserver le choix pour la vidéo suivante et ne pas bloquer la lecture.
- [ ] Vérifier « Automatique », « Off », les pistes traduites/ASR et les sous-titres live existants, sans double sélection ni ancienne réponse appliquée à une nouvelle vidéo.
- [ ] Sur les routes `remoteBypass` et VOD séquentiels, vérifier que le choix audio est masqué ou expliqué, qu’aucun faux choix n’est persisté et que la préférence redevient applicable sur une route compatible.
- [ ] Répéter les smoke tests Music, Stremio, IPTV et Twitch pour confirmer l’isolation des nouveaux choix.

### 4. Direct, DVR et expiration

- [ ] Avec DVR désactivé, retrouver l’ancien comportement live-only et aucune timeline DVR.
- [ ] Avec 5 min puis 15 min, comparer le réglage à la fenêtre réellement publiée par AetherEngine, y compris lorsqu’elle est plus courte ou absente.
- [ ] Borner les seeks gauche/droite à la plage publiée, vérifier la position et le libellé de retard, puis utiliser « Retour au direct ».
- [ ] Mettre l’appareil en stockage contraint sur un appareil de test et vérifier que l’interface ne promet pas une fenêtre supérieure à la fenêtre effective.
- [ ] Laisser expirer une URL, utiliser le retry existant avec nouvelle résolution et vérifier la conservation des sous-titres live.
- [ ] Confirmer qu’aucun chemin live IPTV ou Twitch n’a changé.

### 5. Fiche, chaîne, focus et localisation

- [ ] Replier/déplier une description courte et longue, ouvrir la chaîne depuis la fiche puis depuis le lecteur, et vérifier le Retour ainsi que la restauration du focus et de la position.
- [ ] Couvrir chargement, vide, erreur et Réessayer des détails sans doublon avec IntroDB ni perte des données locales.
- [ ] Relire les 15 catalogues (`en`, `ar`, `de`, `el`, `es`, `fr`, `id`, `it`, `ms`, `pl`, `pt-BR`, `pt-PT`, `ro`, `tr`, `zh-Hans`), y compris erreurs, états vides et labels VoiceOver.
- [ ] Exécuter les non-régressions du navigateur, des deep links, des collections, de l’ordre de l’accueil YouTube et du player AetherEngine.

### 6. Fonctionnalités non livrées

- [ ] Ne pas cocher comme livrés la 4K/HDR, SponsorBlock, les chapitres YouTube, les Shorts verticaux, le chat ou les onglets chaîne complets : ils sont hors de cette passe partielle.
