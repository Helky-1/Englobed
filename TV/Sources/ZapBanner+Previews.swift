import EnglobeDCore
import IPTVKit
import SwiftUI

#if DEBUG
private enum ZapBannerPreviewData {
    static let now = Date(timeIntervalSince1970: 1_700_000_000)

    static func item(_ number: String, _ name: String) -> Item {
        var item = Item(id: "preview-\(number)", name: name, type: "TvChannel")
        item.channelNumber = number
        return item
    }

    static var normal: ZapBannerSnapshot {
        let start = now.addingTimeInterval(-43 * 60)
        let end = now.addingTimeInterval(17 * 60)
        return ZapBannerSnapshot(
            number: "12",
            name: "Info Plus",
            badges: [],
            logo: item("12", "Info Plus"),
            nowTitle: "Le journal de 20 heures",
            nowStart: start,
            nowEnd: end,
            nextTitle: "Météo et sport",
            nextStart: end,
            previous: ZapNeighborSnapshot(
                number: "11",
                name: "France 3",
                logo: item("11", "France 3"),
                program: "Documentaire"
            ),
            next: ZapNeighborSnapshot(
                number: "13",
                name: "Arte",
                logo: item("13", "Arte"),
                program: "Cinéma"
            )
        )
    }

    static var withoutGuide: ZapBannerSnapshot {
        var sample = normal
        sample.nowTitle = nil
        sample.nowStart = nil
        sample.nowEnd = nil
        sample.nextTitle = nil
        sample.nextStart = nil
        return sample
    }

    static var neighborsWithoutGuide: ZapBannerSnapshot {
        var sample = normal
        if var previous = sample.previous {
            previous.program = nil
            sample.previous = previous
        }
        if var next = sample.next {
            next.program = nil
            sample.next = next
        }
        return sample
    }
}

#Preview("Bandeau") {
    ZapBannerLayout(content: ZapBannerPreviewData.normal, phase: .idle, now: ZapBannerPreviewData.now)
        .background(Color.black)
}

#Preview("Sans EPG") {
    ZapBannerLayout(content: ZapBannerPreviewData.withoutGuide, phase: .idle, now: ZapBannerPreviewData.now)
        .background(Color.black)
}

#Preview("Libération") {
    ZapBannerLayout(
        content: ZapBannerPreviewData.normal,
        phase: .releasing(secondsLeft: 2),
        now: ZapBannerPreviewData.now
    )
    .background(Color.black)
}

#Preview("Mémoire tampon") {
    ZapBannerLayout(content: ZapBannerPreviewData.normal, phase: .buffering, now: ZapBannerPreviewData.now)
        .background(Color.black)
}

#Preview("Voisines sans EPG") {
    ZapBannerLayout(
        content: ZapBannerPreviewData.neighborsWithoutGuide,
        phase: .idle,
        now: ZapBannerPreviewData.now
    )
    .background(Color.black)
}

#Preview("Barre live avec EPG") {
    LivePlaybackBar(
        channelId: "preview",
        previewSnapshot: LivePlaybackSnapshot(
            number: "12",
            name: "Info Plus",
            logo: ZapBannerPreviewData.item("12", "Info Plus"),
            nowTitle: "Le journal de 20 heures",
            nowStart: ZapBannerPreviewData.now.addingTimeInterval(-20 * 60),
            nowEnd: ZapBannerPreviewData.now.addingTimeInterval(25 * 60),
            nextTitle: "Météo",
            nextStart: ZapBannerPreviewData.now.addingTimeInterval(25 * 60)
        )
    )
    .padding()
    .background(Color.black)
}

#Preview("Barre live sans EPG") {
    LivePlaybackBar(
        channelId: "preview",
        previewSnapshot: LivePlaybackSnapshot(
            number: "4",
            name: "TF1",
            logo: ZapBannerPreviewData.item("4", "TF1"),
            nowTitle: nil,
            nowStart: nil,
            nowEnd: nil,
            nextTitle: nil,
            nextStart: nil
        )
    )
    .padding()
    .background(Color.black)
}
#endif
