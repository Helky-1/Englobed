# Twitch — résolution proxy-only

> **Date :** 31 décembre 2026<br>
> **Base :** `main` @ `7d36b42c7b80bef3601e4b9feff0a6786919a2b1`<br>
> **Branche :** `vibe/twitch-proxy-only-cd0b3f` — changements locaux, sans commit ni push<br>
> **Statut :** `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` — RP-31 ouvert

## 1. Arbitrages rendus

1. **Supprimer le fallback direct.** Le catch de `TwitchStreamResolver.resolvePlayback` qui choisissait VOD-delay puis Usher après `proxyPassthrough` ou `proxyUnavailable` est supprimé. Ces erreurs sont désormais propagées au lieu de déclencher une connexion directe.
2. **Conserver les valeurs mais rendre l’UI proxy-only.** Les valeurs stockées `delay` / `mute` / `off`, les signatures publiques et les types historiques restent compatibles. L’écran Réglages ne propose plus de choisir un fallback direct : il affiche `Proxy only` et présente l’ancienne préférence comme héritée.

Ces arbitrages lèvent l’incompatibilité initiale entre la contrainte « aucun fallback direct » et le comportement existant. Ils acceptent explicitement une disponibilité de lecture réduite lorsque tous les proxys échouent.

## 2. Matrice de préservation des exigences

| Exigence | Traitement et preuve statique |
|---|---|
| Maintenir les proxys community | `TwitchProxyConfig.livePlaylistBases`, la course parallèle, les timeouts, le sticky host et le cooldown sont inchangés. |
| Maintenir les proxys personnalisés | `customPlaylistProxyURL`, les placeholders `$channel` / `{channel}` / `[channel]` et les query items existants sont inchangés. Un test couvre un host personnalisé arbitraire. |
| Conserver la résolution via proxy | `TwitchStreamResolver` retourne toujours `TwitchPlaybackOffer(delivery: .communityProxy)` avec les qualités parsées et les headers proxy. |
| Préserver les configurations | Les clés UserDefaults, les valeurs `delay` / `mute` / `off`, les paramètres publics `oauthToken` / `adProtection` et les initialiseurs publics sont conservés. |
| Ne jamais contourner le proxy | Plus aucun appel de production à `TwitchUsherPlaylist.resolvePlayback` ou `TwitchLiveVodResolver.resolvePlayback`. Un master Usher injecté est refusé par `isAllowedPlaylistMasterURL`. |
| Ne jamais fallback direct silencieusement | Les erreurs `proxyUnavailable` et `proxyPassthrough` sont propagées ; `TwitchItemBridge` ajoute leur `localizedDescription` au message affiché. |
| Ne jamais transmettre OAuth à un proxy tiers | `TwitchService.optionalOAuthToken()` est supprimé. Le resolver ignore le paramètre historique et `TwitchAdFreePlaylistResolver.streamHeaders` ne contient ni `Authorization` ni `Proxy-Authorization`. |
| Erreurs de proxy explicites | Les deux cas `TwitchError` sont conservés et leur détail est ajouté au message de playback via la clé localisée existante `Error: %@`. |

## 3. Changements de code

- `Packages/TwitchKit/Sources/TwitchKit/TwitchAdFreePlaylistResolver.swift`
  - suppression du fallback VOD-delay/Usher ;
  - conservation des API publiques ;
  - injection interne `masterResolver` pour tester sans réseau ;
  - paramètre OAuth historique explicitement ignoré.
- `Packages/TwitchKit/Sources/TwitchKit/TwitchService.swift`
  - suppression de la récupération OAuth propre au fallback ;
  - appels de résolution inchangés pour les appelants publics.
- `Packages/TwitchKit/Sources/TwitchKit/TwitchHLSPlaylist.swift`
  - commentaires des valeurs historiques alignés sur le comportement proxy-only, sans changement de raw values ni de computed properties.
- `TV/Sources/TwitchItemBridge.swift`
  - détail de l’erreur proxy ajouté au message utilisateur.
- `TV/Sources/SettingsView+Playback.swift`
  - chooser Delay/Mute/Off remplacé par `fact(L("Playback"), L("Proxy only"))` ;
  - ancienne valeur toujours lue et affichée comme héritée, jamais réécrite ;
  - ancienne note Usher/VOD supprimée.
- `scripts/localization/tv-strings.json` et `TV/Localization/*/Localizable.strings`
  - trois clés ajoutées dans les 15 catalogues avec la fonction `write_merged_strings` du script du dépôt.

## 4. Tests ajoutés — tous `NOT_RUN`

Fichier : `Packages/TwitchKit/Tests/TwitchKitTests/TwitchStreamResolverTests.swift`.

1. `customProxySuccessPreservesResolutionAndLegacyModes` : template personnalisé transmis, login normalisé, qualités et delivery community conservés pour les trois modes, `resolveHLSURL` identique, host sticky restauré après le test.
2. `proxyFailuresPropagateForEveryLegacyMode` : `proxyUnavailable` et `proxyPassthrough` propagés pour `delay`, `mute` et `off`.
3. `directMasterURLIsRejected` : un master Usher injecté produit `proxyUnavailable`.
4. `proxyHeadersExcludeOAuthCredentials` : absence d’`Authorization`, de `Proxy-Authorization` et de valeurs `OAuth` / `Bearer`.

Les tests existants Usher/VOD-delay sont conservés : ils couvrent des types publics historiques, pas le chemin applicatif de résolution. Aucun test n’a été désactivé.

## 5. Contrôles statiques exécutés

- `git diff --check` : réussi.
- Recherche repo-wide : zéro appel de production `TwitchUsherPlaylist.resolvePlayback` / `TwitchLiveVodResolver.resolvePlayback`.
- Recherche élargie : zéro appel externe aux méthodes réseau/URL de Usher/GQL/VOD ; les références restantes sont internes à ces types historiques ou à des constantes de modèle sans réseau.
- Recherche : zéro référence `optionalOAuthToken` ou à l’ancienne note Usher/VOD dans les sources.
- Diff des déclarations publiques : aucun changement de signature ; `TwitchProxyConfig.swift` est inchangé.
- Délimiteurs lexicaux équilibrés sur les six fichiers Swift modifiés/créés ; ce contrôle n’est ni un parse ni un type-check.
- `git diff --check` et contrôle des fichiers non suivis : réussis, aucun marqueur de conflit.
- `python3 -B -m json.tool scripts/localization/tv-strings.json` : réussi.
- Exactement trois ajouts par catalogue ; contrôle ciblé des nouvelles clés, de leur unicité et de leurs placeholders : **3 clés / 15 catalogues**, réussi.
- `python3 -B scripts/localization/build.py --check-youtube` : réussi, **364 clés / 15 catalogues**.
- Liens Markdown relatifs des documents touchés : valides.
- Scan des lignes ajoutées et des nouveaux fichiers : aucun motif de credential à haute confiance.

## 6. Validations non exécutées et risques restants

- **Compilation et tests `NOT_RUN`** : `swift`, `swiftc`, `xcodebuild`, `xcodegen` et `sourcekit-lsp` sont absents. Les nouveaux tests peuvent contenir des erreurs de type ou de concurrence non détectées statiquement.
- **Régénération localisation complète `NOT_RUN`** : le checkout upstream AIOStreams requis par `build.py <checkout>` est absent. Seule la fonction de fusion du script a été utilisée ; les autres entrées et les `.stringsdict` sont inchangés.
- **Proxys réels `NOT_RUN`** : aucune requête réseau n’a été faite. La disponibilité des hosts community et des templates personnalisés doit être mesurée sur Apple TV.
- **Disponibilité dégradée assumée :** si tous les proxys échouent, la lecture s’arrête avec une erreur explicite au lieu de basculer sur Usher/VOD-delay.
- **UI `NOT_RUN` :** focus, VoiceOver, Dynamic Type et lisibilité du `fact` et de la note héritée restent à recetter.
- **Validation d’URL inchangée :** aucune allowlist ou obligation HTTPS n’a été ajoutée, car cela pourrait casser des configurations légitimes. Tout durcissement ultérieur exige une matrice de compatibilité et un arbitrage séparé.
- **Types directs historiques conservés :** `TwitchUsherPlaylist`, `TwitchGQLPlayback` et `TwitchLiveVodResolver` restent publics pour compatibilité de package. Leur absence d’appelant est vérifiée dans les sources de production actuelles, pas garantie pour un consommateur externe au package.

## 7. Validations requises pour clore RP-31

1. Exécuter `swift test --package-path Packages/TwitchKit`, puis les six suites SPM et les builds tvOS requis.
2. Essayer au moins un proxy community et un proxy personnalisé existant, y compris leurs redirections et qualités HLS.
3. Provoquer `proxyUnavailable` et `proxyPassthrough` et vérifier qu’aucune requête Usher/VOD-delay ne suit et que le message détaille la cause.
4. Vérifier qu’aucun header OAuth n’est envoyé au proxy et que les réglages stockés sont inchangés après navigation.
5. Recetter les Réglages Twitch sur Apple TV : `Proxy only`, préférence héritée, focus, VoiceOver et Dynamic Type.
6. Consigner les preuves datées dans `docs/validation.md` avant tout changement de statut de RP-31.
