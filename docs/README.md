# docs/

Captures d’écran Apple TV sous [`screenshots/`](screenshots/) — aperçu UI (connexion Stremio, rail, accueil, fiche, versions, lecteur, réglages).

**Périmètre produit documenté :** Stremio + IPTV + Twitch uniquement (lecteur AetherEngine, skip IntroDB via `api.introdb.app`). Pas de Jellyfin, Party, MultiView, VOD Xtream, catch-up, favoris IPTV, Trakt, etc.

La doc contributeur / architecture / build / anti-ban IPTV / perf (SWR + SQLite indexé, fenêtre UI, ids namespacés, M3U stream, Mode Allégé, reconnexion live, guide UIKit) est dans le [README racine](../README.md). Contraintes agents : [`CLAUDE.md`](../CLAUDE.md) et [`.cursor/rules/`](../.cursor/rules/) (dont `englobed-iptv-perf.mdc`). Packages : [`StremioKit`](../Packages/StremioKit/), [`IPTVKit`](../Packages/IPTVKit/), [`TwitchKit`](../Packages/TwitchKit/), [`EnglobeDCore`](../Packages/EnglobeDCore/).

## Scripts dev

- [`scripts/dev/diagnose-stremio-watched.ps1`](../scripts/dev/diagnose-stremio-watched.ps1) — diagnostique local bitfield `state.watched` Stremio vs épisodes Cinemeta (même logique qu’EnglobeD) ; n’envoie les identifiants qu’à api.strem.io / Cinemeta.
