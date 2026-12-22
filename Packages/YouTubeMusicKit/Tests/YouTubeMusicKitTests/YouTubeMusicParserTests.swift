import Foundation
import Testing
@testable import YouTubeMusicKit

// MARK: - Fixtures modélisées sur les réponses réelles de music.youtube.com

/// Carrousel d'accueil réel (structure observée sur `FEmusic_home` en invité) :
/// en-tête + `musicTwoRowItemRenderer`, une collection playlist et un titre.
let homeCarouselJSON = #"""
{
  "contents": {
    "singleColumnBrowseResultsRenderer": {
      "tabs": [
        { "tabRenderer": { "content": { "sectionListRenderer": { "contents": [
          { "musicCarouselShelfRenderer": {
            "header": { "musicCarouselShelfBasicHeaderRenderer": {
              "title": { "runs": [ { "text": "Easy evening" } ] },
              "strapline": { "runs": [ { "text": "RESET" } ] }
            } },
            "contents": [
              { "musicTwoRowItemRenderer": {
                "thumbnailRenderer": { "musicThumbnailRenderer": { "thumbnail": { "thumbnails": [
                  { "url": "https://yt3.example/img=w226-h226", "width": 226, "height": 226 },
                  { "url": "https://yt3.example/img=w544-h544", "width": 544, "height": 544 }
                ] } } },
                "title": { "runs": [ { "text": "Mellow Pop Classics", "navigationEndpoint": {
                  "browseEndpoint": {
                    "browseId": "VLRDCLAK5uy_nDL8KeBrUagwyISwNmyEiSfYgz1gVCesg",
                    "params": "ggMEgAKPAw%3D%3D",
                    "browseEndpointContextSupportedConfigs": {
                      "browseEndpointContextMusicConfig": { "pageType": "MUSIC_PAGE_TYPE_PLAYLIST" }
                    }
                  }
                } } ] },
                "subtitle": { "runs": [
                  { "text": "Robbie Williams" }, { "text": ", " }, { "text": "Avril Lavigne" }
                ] },
                "navigationEndpoint": { "browseEndpoint": {
                  "browseId": "VLRDCLAK5uy_nDL8KeBrUagwyISwNmyEiSfYgz1gVCesg",
                  "params": "ggMEgAKPAw%3D%3D",
                  "browseEndpointContextSupportedConfigs": {
                    "browseEndpointContextMusicConfig": { "pageType": "MUSIC_PAGE_TYPE_PLAYLIST" }
                  }
                } }
              } },
              { "musicTwoRowItemRenderer": {
                "thumbnailRenderer": { "musicThumbnailRenderer": { "thumbnail": { "thumbnails": [
                  { "url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg" }
                ] } } },
                "title": { "runs": [ { "text": "Some Song", "navigationEndpoint": {
                  "watchEndpoint": { "videoId": "dQw4w9WgXcQ" }
                } } ] },
                "subtitle": { "runs": [ { "text": "Some Artist" } ] },
                "navigationEndpoint": { "watchEndpoint": { "videoId": "dQw4w9WgXcQ" } }
              } }
            ]
          } }
        ] } } } }
      ]
    }
  }
}
"""#

/// Rayon de titres (`musicShelfRenderer` + `musicResponsiveListItemRenderer`).
let trackShelfJSON = #"""
{
  "contents": {
    "singleColumnBrowseResultsRenderer": {
      "tabs": [
        { "tabRenderer": { "content": { "sectionListRenderer": { "contents": [
          { "musicShelfRenderer": {
            "header": { "musicShelfBasicHeaderRenderer": {
              "title": { "runs": [ { "text": "Tracks" } ] }
            } },
            "contents": [
              { "musicResponsiveListItemRenderer": {
                "thumbnail": { "musicThumbnailRenderer": { "thumbnail": { "thumbnails": [
                  { "url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg" }
                ] } } },
                "flexColumns": [
                  { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [
                    { "text": "Get Lucky", "navigationEndpoint": { "watchEndpoint": { "videoId": "dQw4w9WgXcQ" } } }
                  ] } } },
                  { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [
                    { "text": "Daft Punk", "navigationEndpoint": { "browseEndpoint": {
                      "browseId": "UC123artist",
                      "browseEndpointContextSupportedConfigs": {
                        "browseEndpointContextMusicConfig": { "pageType": "MUSIC_PAGE_TYPE_ARTIST" }
                      }
                    } } },
                    { "text": " • " },
                    { "text": "Random Access Memories", "navigationEndpoint": { "browseEndpoint": {
                      "browseId": "MPREb_album1",
                      "browseEndpointContextSupportedConfigs": {
                        "browseEndpointContextMusicConfig": { "pageType": "MUSIC_PAGE_TYPE_ALBUM" }
                      }
                    } } },
                    { "text": " • " },
                    { "text": "4:08" }
                  ] } } }
                ],
                "playlistItemData": { "videoId": "dQw4w9WgXcQ" }
              } }
            ]
          } }
        ] } } } }
      ]
    }
  }
}
"""#

/// File d'attente `next` (radio RDAMVM) : `playlistPanelVideoRenderer`.
let watchQueueJSON = #"""
{
  "queueDatas": [
    { "content": { "playlistPanelRenderer": { "contents": [
      { "playlistPanelVideoRenderer": {
        "videoId": "dQw4w9WgXcQ",
        "title": { "runs": [ { "text": "Get Lucky" } ] },
        "longBylineText": { "runs": [
          { "text": "Daft Punk" }, { "text": " • " }, { "text": "Random Access Memories" }
        ] },
        "lengthSeconds": "248",
        "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg" } ] }
      } },
      { "playlistPanelVideoRenderer": {
        "videoId": "abcdefghijk",
        "title": { "runs": [ { "text": "One More Time" } ] },
        "longBylineText": { "runs": [ { "text": "Daft Punk" } ] },
        "lengthSeconds": "320",
        "thumbnail": { "thumbnails": [ { "url": "https://i.ytimg.com/vi/abcdefghijk/hqdefault.jpg" } ] }
      } },
      { "playlistPanelVideoRenderer": {
        "videoId": "dQw4w9WgXcQ",
        "title": { "runs": [ { "text": "Get Lucky (duplicate)" } ] },
        "longBylineText": { "runs": [ { "text": "Daft Punk" } ] },
        "lengthSeconds": "248",
        "thumbnail": { "thumbnails": [] }
      } }
    ] } } }
  ]
}
"""#

/// Page « humeurs & genres » : boutons de navigation.
let moodsJSON = #"""
{
  "contents": {
    "singleColumnBrowseResultsRenderer": {
      "tabs": [
        { "tabRenderer": { "content": { "sectionListRenderer": { "contents": [
          { "musicCarouselShelfRenderer": { "contents": [
            { "musicNavigationButtonRenderer": {
              "buttonText": { "runs": [ { "text": "Chill" } ] },
              "clickCommand": { "browseEndpoint": {
                "browseId": "FEmusic_moods_and_genres_category",
                "params": "ggMPOg1O"
              } }
            } },
            { "musicNavigationButtonRenderer": {
              "buttonText": { "simpleText": "Workout" },
              "clickCommand": { "browseEndpoint": {
                "browseId": "FEmusic_moods_and_genres_category2"
              } }
            } }
          ] } }
        ] } } } }
      ]
    }
  }
}
"""#

/// Page album : en-tête `musicDetailHeaderRenderer` + rayon de titres.
let albumPageJSON = #"""
{
  "contents": {
    "singleColumnBrowseResultsRenderer": {
      "tabs": [
        { "tabRenderer": { "content": { "sectionListRenderer": { "contents": [
          { "musicDetailHeaderRenderer": {
            "title": { "runs": [ { "text": "Random Access Memories" } ] },
            "subtitle": { "runs": [ { "text": "Daft Punk" }, { "text": " • " }, { "text": "2013" } ] },
            "thumbnail": { "musicThumbnailRenderer": { "thumbnail": { "thumbnails": [
              { "url": "https://lh3.example/album.jpg" }
            ] } } }
          } },
          { "musicShelfRenderer": {
            "contents": [
              { "musicResponsiveListItemRenderer": {
                "flexColumns": [
                  { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [
                    { "text": "Get Lucky" }
                  ] } } },
                  { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [
                    { "text": "Daft Punk" }, { "text": " • " }, { "text": "4:08" }
                  ] } } }
                ],
                "playlistItemData": { "videoId": "dQw4w9WgXcQ" }
              } }
            ]
          } }
        ] } } } }
      ]
    }
  }
}
"""#

// MARK: - Tests parseur

@Test func parsesHomeCarouselShelf() throws {
    let answer = try JSONSerialization.jsonObject(with: jsonString(homeCarouselJSON)) as! [String: Any]
    let shelves = YouTubeMusicParser.shelves(from: answer)

    #expect(shelves.count == 1)
    let shelf = shelves[0]
    #expect(shelf.title == "Easy evening")
    #expect(shelf.strapline == "RESET")
    #expect(shelf.items.count == 2)

    // Collection playlist : browse ID, pageType, vignette meilleure résolution.
    guard case .collection(let playlist) = shelf.items[0] else {
        Issue.record("Expected a collection, got \(shelf.items[0])")
        return
    }
    #expect(playlist.title == "Mellow Pop Classics")
    #expect(playlist.browseID == "VLRDCLAK5uy_nDL8KeBrUagwyISwNmyEiSfYgz1gVCesg")
    #expect(playlist.kind == .playlist)
    #expect(playlist.subtitle == "Robbie Williams, Avril Lavigne")
    #expect(playlist.thumbnailURL == "https://yt3.example/img=w544-h544")
    #expect(playlist.params == "ggMEgAKPAw%3D%3D")

    // Titre : watchEndpoint → MusicSong.
    guard case .song(let song) = shelf.items[1] else {
        Issue.record("Expected a song, got \(shelf.items[1])")
        return
    }
    #expect(song.videoID.rawValue == "dQw4w9WgXcQ")
    #expect(song.title == "Some Song")
    #expect(song.artists == ["Some Artist"])
}

@Test func parsesResponsiveListItemSong() throws {
    let answer = try JSONSerialization.jsonObject(with: jsonString(trackShelfJSON)) as! [String: Any]
    let shelves = YouTubeMusicParser.shelves(from: answer)

    #expect(shelves.count == 1)
    #expect(shelves[0].title == "Tracks")
    let songs = shelves[0].songs
    #expect(songs.count == 1)
    let song = songs[0]
    #expect(song.videoID.rawValue == "dQw4w9WgXcQ")
    #expect(song.title == "Get Lucky")
    #expect(song.artists == ["Daft Punk"])
    #expect(song.artistBrowseIDs == ["UC123artist"])
    #expect(song.album == "Random Access Memories")
    #expect(song.albumBrowseID == "MPREb_album1")
    #expect(song.durationSeconds == 248)
    #expect(song.durationText == "4:08")
    #expect(song.thumbnailURL == "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg")
}

@Test func parsesWatchQueueAndDeduplicates() throws {
    let answer = try JSONSerialization.jsonObject(with: jsonString(watchQueueJSON)) as! [String: Any]
    let songs = YouTubeMusicParser.watchQueue(from: answer)

    // Le doublon (même video ID) est supprimé, l'ordre est conservé.
    #expect(songs.count == 2)
    #expect(songs[0].videoID.rawValue == "dQw4w9WgXcQ")
    #expect(songs[0].title == "Get Lucky")
    #expect(songs[0].artists == ["Daft Punk"])
    #expect(songs[0].album == "Random Access Memories")
    #expect(songs[0].durationSeconds == 248)
    #expect(songs[1].videoID.rawValue == "abcdefghijk")
    #expect(songs[1].title == "One More Time")
    #expect(songs[1].durationSeconds == 320)
}

@Test func parsesMoodGenres() throws {
    let answer = try JSONSerialization.jsonObject(with: jsonString(moodsJSON)) as! [String: Any]
    let moods = YouTubeMusicParser.moodGenres(from: answer)

    #expect(moods.count == 2)
    #expect(moods[0].title == "Chill")
    #expect(moods[0].browseID == "FEmusic_moods_and_genres_category")
    #expect(moods[0].params == "ggMPOg1O")
    #expect(moods[1].title == "Workout")
    #expect(moods[1].params == nil)
}

@Test func parsesCollectionPageHeaderAndTracks() throws {
    let answer = try JSONSerialization.jsonObject(with: jsonString(albumPageJSON)) as! [String: Any]
    let page = YouTubeMusicParser.collectionPage(from: answer)

    #expect(page.title == "Random Access Memories")
    #expect(page.subtitle == "Daft Punk • 2013")
    #expect(page.thumbnailURL == "https://lh3.example/album.jpg")
    #expect(page.songs.count == 1)
    #expect(page.songs[0].title == "Get Lucky")
    #expect(page.songs[0].durationSeconds == 248)
}

@Test func toleratesMalformedResponses() {
    // Réponses vides ou inattendues : aucun crash, résultats vides.
    #expect(YouTubeMusicParser.shelves(from: [:]).isEmpty)
    #expect(YouTubeMusicParser.shelves(from: ["contents": "nope"]).isEmpty)
    #expect(YouTubeMusicParser.watchQueue(from: [:]).isEmpty)
    #expect(YouTubeMusicParser.moodGenres(from: [:]).isEmpty)
    let page = YouTubeMusicParser.collectionPage(from: [:])
    #expect(page.title.isEmpty)
    #expect(page.shelves.isEmpty)
}

@Test func searchResponseTabbedStructure() throws {
    // La recherche expose `tabbedSearchResultsRenderer` au lieu de
    // `singleColumnBrowseResultsRenderer` : le parcours en profondeur l'absorbe.
    let searchJSON = #"""
    {
      "contents": {
        "tabbedSearchResultsRenderer": {
          "tabs": [
            { "tabRenderer": { "content": { "sectionListRenderer": { "contents": [
              { "musicShelfRenderer": {
                "header": { "musicShelfBasicHeaderRenderer": { "title": { "runs": [ { "text": "Songs" } ] } } },
                "contents": [
                  { "musicResponsiveListItemRenderer": {
                    "flexColumns": [
                      { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [ { "text": "Get Lucky" } ] } } },
                      { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [ { "text": "Daft Punk" } ] } } }
                    ],
                    "playlistItemData": { "videoId": "dQw4w9WgXcQ" }
                  } }
                ]
              } }
            ] } } } }
          ]
        }
      }
    }
    """#
    let answer = try JSONSerialization.jsonObject(with: jsonString(searchJSON)) as! [String: Any]
    let page = MusicSearchPage(shelves: YouTubeMusicParser.shelves(from: answer))
    #expect(page.shelves.count == 1)
    #expect(page.songs.count == 1)
    #expect(page.songs[0].title == "Get Lucky")
    #expect(page.songs[0].artists == ["Daft Punk"])
}
