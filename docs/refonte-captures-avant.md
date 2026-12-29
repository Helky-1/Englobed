# Refonte — captures de référence « avant » à prendre sur Apple TV

Lot R0 (28/12/2026). Base : `main` au commit `7ea927c`, build IPA issu du workflow manuel « Build IPA » sur la branche `refonte/R0-base-saine`.

Ces captures figent l'état actuel avant la refonte graphique. Elles serviront de référence « avant » pour chaque lot R4 à R10. Les captures de `docs/screenshots/` datent du 22/12 et ne doivent pas être utilisées comme état courant.

Conditions de prise de vue :
- Apple TV 4K (2e ou 3e génération), tvOS 26.6 ou plus ; aucun repli tvOS 18 à recetter pour la cible courante.
- Build IPA non signé installable (Signulous), lancé depuis l'écran d'accueil Apple TV.
- Pour chaque écran : une capture au repos et, si l'écran a du focus, une capture avec l'élément focalisé visible.
- Noter à côté de chaque capture : date, version tvOS, mode (clair/sombre ambiant sans importance), Mode Allégé on/off si pertinent, et tout contenu de compte de test (pas de données personnelles).
- Un écran par ligne ci-dessous ; cocher et dater au fur et à mesure, ou indiquer « ignoré » avec la raison (contenu absent, compte non lié, etc.).

## Navigation et shell
- [ ] Shell — navigation actuelle (rail maison ou onglets en haut selon le réglage tvNavigation), accueil
- [ ] Shell — même navigation dans l'autre mode (changer le réglage tvNavigation)
- [ ] Shell — mini-lecteur Music visible sur un écran de contenu
- [ ] Shell — « Prevent accidental exit » : message de confirmation au Retour sur le premier niveau

## Stremio
- [ ] Accueil Stremio — haut de page (premières rangées)
- [ ] Accueil Stremio — rangée « Reprendre » / wide row avec progression
- [ ] Découvrir
- [ ] Catalogue — grille d'affiches
- [ ] Catalogue — « Tout voir »
- [ ] Recherche — état initial (champ vide)
- [ ] Recherche — résultats (plusieurs types)
- [ ] Fiche film — en-tête, métadonnées, résumé, actions
- [ ] Fiche série — saisons et épisodes
- [ ] Fiche — casting
- [ ] Choix de version (Versions) — panneau des streams
- [ ] Favoris / bibliothèque Stremio
- [ ] Connexion Stremio — écran QR / code
- [ ] Menu d'action d'un item (appui long)

## YouTube
- [ ] Accueil YouTube — mode roadmap (hero « Reprendre » + rangées)
- [ ] Accueil YouTube — mode legacy (réglage youtubeLegacyNavigation)
- [ ] Abonnements
- [ ] Explorer (avec filtres Musique/Gaming/Infos)
- [ ] Bibliothèque (historique, Watch Later, favoris, playlists)
- [ ] Recherche YouTube — résultats
- [ ] Fiche vidéo YouTube (description, actions)
- [ ] Chaîne YouTube
- [ ] Collection / playlist YouTube
- [ ] Menu long d'une carte YouTube (fullScreenCover)
- [ ] Lecteur YouTube legacy (réglage youtubeLegacyPlayer), si activable

## YouTube Music
- [ ] Accueil Music (en-tête roadmap et, si activable, legacy header)
- [ ] Bibliothèque Music (albums / playlists / artistes enregistrés)
- [ ] Album — en-tête de collection et liste de titres
- [ ] Playlist — en-tête et liste de titres
- [ ] Artiste
- [ ] « En lecture » — avec paroles affichées
- [ ] « En lecture » — sans paroles
- [ ] « En lecture » — legacy Now Playing (réglage youtubeMusicLegacyNowPlaying), si activable
- [ ] File d'attente Music
- [ ] Options Music (Shuffle, Repeat, vitesse, minuteur)
- [ ] Mini-lecteur — capsule en bas d'écran
- [ ] Statistiques et mixes Music (US-11.1)

## Lecteur vidéo
- [ ] Lecteur VOD — habillage visible (titre, barre de progression, boutons)
- [ ] Lecteur VOD — panneaux ouverts (épisodes/chapitres, à suivre, infos)
- [ ] Lecteur — badge de saut d'intro (IntroDB / SponsorBlock manuel)
- [ ] Lecteur — écran d'attente / chargement
- [ ] Lecteur YouTube — habillage avec file « Up next »
- [ ] Lecteur direct — DVR (barre de temps, retour au direct)
- [ ] Navigateur de chaînes dans le lecteur (PlayerChannelBrowser)

## IPTV / Direct
- [ ] Accueil Direct (LiveTV) — rangées et catégories
- [ ] Grille des chaînes
- [ ] Guide TV (structure UIKit) — ligne focalisée et programme en cours
- [ ] Bandeau de zapping (ZapBanner)

## Twitch
- [ ] Parcours Twitch — liste des streams (cartes)
- [ ] Lecteur Twitch — habillage et chat (TwitchChatOverlay)
- [ ] Liaison du compte Twitch — écran Device Flow (code + QR)

## Réglages
- [ ] Réglages — section Interface / apparence (couleur d'accent, fond, affiches, Mode Allégé)
- [ ] Réglages — section Lecture
- [ ] Réglages — section IPTV
- [ ] Réglages — section YouTube (dont filtres de contenu, SponsorBlock)
- [ ] Réglages — section YouTube Music
- [ ] Réglages — section Compte / À propos
- [ ] Réglages — données locales (export/import QR)

## États transverses (sur un écran témoin au choix, à documenter)
- [ ] État de chargement (squelette ou indicateur)
- [ ] État vide (contenu absent)
- [ ] État d'erreur avec bouton « Réessayer »
- [ ] Mode hors ligne — contenu en cache encore visible
- [ ] Mode Allégé activé — même écran témoin que ci-dessus
- [ ] Réduire la transparence activé — même écran témoin
- [ ] Gros plan du focus actuel : carte focalisée (anneau violet) et commande focalisée

## Annexes
- [ ] Top Shelf (depuis l'écran d'accueil Apple TV, app EnglobeD sélectionnée)
- [ ] Diagnostic YouTube — panneau et QR code
