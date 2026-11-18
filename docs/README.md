# docs/

Captures d’écran Apple TV sous [`screenshots/`](screenshots/) — aperçu UI (connexion Stremio, rail, accueil, fiche, versions, lecteur, réglages).

**Périmètre produit documenté :** Stremio + IPTV + Twitch uniquement (lecteur AetherEngine, skip IntroDB). Pas de Jellyfin, Party, MultiView, VOD Xtream, catch-up, Trakt, etc.

La doc contributeur / architecture / build est dans le [README racine](../README.md).

## Scripts dev

- [`scripts/dev/diagnose-stremio-watched.ps1`](../scripts/dev/diagnose-stremio-watched.ps1) — diagnostique local bitfield `state.watched` Stremio vs épisodes Cinemeta (même logique qu’EnglobeD) ; n’envoie les identifiants qu’à api.strem.io / Cinemeta.
