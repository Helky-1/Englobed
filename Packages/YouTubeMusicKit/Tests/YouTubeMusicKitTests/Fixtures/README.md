# Fixtures de collections YouTube Music

Extraits de réponses InnerTube `WEB_REMIX` obtenues anonymement avec le client
`1.20261213.16.00`, en `hl=fr` et `gl=FR`, sur des contenus publics. Aucune réponse
authentifiée ou privée n’est utilisée.

| Fichier | Contenu capturé |
| --- | --- |
| `playlist-editorial.json` | Playlist éditoriale « Feel-Good Pop & Rock » : en-tête `musicResponsiveHeaderRenderer` et 81 titres dans `twoColumnBrowseResultsRenderer.secondaryContents` / `musicPlaylistShelfRenderer`. Le token de continuation de rayons associés est conservé pour vérifier qu’il n’est pas suivi comme une page de titres. |
| `album.json` | Album public « Random Access Memories » : en-tête et 13 titres dans `secondaryContents` / `musicShelfRenderer`. |
| `mix.json` | File `next` publique d’un mix : 50 `playlistPanelVideoRenderer`, limitée à `musicQueueRenderer.content`. |
| `playlist-long-page-1.json` | Première page d’une playlist publique longue : 100 titres et le `continuationItemRenderer` du rayon. L’en-tête et les informations de curateur sont exclus. |
| `playlist-long-page-2.json` | Suite réelle de cette playlist : 71 titres dans `onResponseReceivedActions[0].appendContinuationItemsAction.continuationItems`. |

Les deux pages longues contiennent 171 entrées, 165 `videoId` distincts et 171
`playlistSetVideoId` distincts. Les répétitions sont conservées avec une identité
d’occurrence `queueEntryID` propre à chaque entrée ; un `videoID` seul ne suffit pas à
identifier une ligne ou une mutation.

Les `responseContext`, visitor IDs, paramètres de suivi, menus et données de compte sont
retirés. Les fixtures sont des extraits fonctionnels des réponses, pas des captures brutes.
Les tests les chargent via `Bundle.module` et `MockHTTP`, sans réseau.
