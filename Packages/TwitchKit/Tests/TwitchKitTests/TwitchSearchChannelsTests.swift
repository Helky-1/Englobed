import Foundation
import Testing
@testable import TwitchKit

@Test func searchChannelDTODecodesLiveAndOffline() throws {
    let json = """
    {
      "data": [
        {
          "broadcaster_language": "en",
          "broadcaster_login": "loserfruit",
          "display_name": "Loserfruit",
          "game_id": "",
          "game_name": "",
          "id": "41245072",
          "is_live": false,
          "tags": [],
          "thumbnail_url": "https://static-cdn.jtvnw.net/jtv_user_pictures/example-profile_image-300x300.png",
          "title": "",
          "started_at": ""
        },
        {
          "broadcaster_language": "en",
          "broadcaster_login": "a_seagull",
          "display_name": "A_Seagull",
          "game_id": "506442",
          "game_name": "DOOM Eternal",
          "id": "19070311",
          "is_live": true,
          "tags": ["English"],
          "thumbnail_url": "https://static-cdn.jtvnw.net/jtv_user_pictures/example-profile_image-300x300.png",
          "title": "ranked",
          "started_at": "2020-03-18T17:56:00Z"
        }
      ],
      "pagination": { "cursor": "Mg==" }
    }
    """.data(using: .utf8)!

    struct Page: Decodable {
        let data: [TwitchSearchChannelDTO]
    }
    let page = try JSONDecoder().decode(Page.self, from: json)
    #expect(page.data.count == 2)

    let offline = page.data[0]
    #expect(offline.broadcasterLogin == "loserfruit")
    #expect(offline.isLive == false)
    #expect(offline.gameID == nil)
    #expect(offline.title == nil)
    #expect(offline.startedAt == nil)

    let live = page.data[1]
    #expect(live.isLive == true)
    #expect(live.gameName == "DOOM Eternal")
    #expect(live.title == "ranked")
    #expect(live.startedAt == "2020-03-18T17:56:00Z")

    let asStream = live.asStreamDTO()
    #expect(asStream.userLogin == "a_seagull")
    #expect(asStream.isLive == true)
    #expect(asStream.title == "ranked")
}
