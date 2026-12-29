import SwiftUI

struct HeroHeaderMetrics {
    let textWidth: CGFloat
    let logoSize: CGSize
    let contentHeight: CGFloat?
    let artworkHeight: CGFloat
    let alignsContentToBottom: Bool
    let contentSpacing: CGFloat
    let metadataAdditionalTopSpacing: CGFloat
    let actionsAdditionalTopSpacing: CGFloat
    let actionSpacing: CGFloat
    let summaryLineSpacing: CGFloat
    let metadataLineLimit: Int?
    let usesLongGradient: Bool

    static let standard = HeroHeaderMetrics(
        textWidth: 820,
        logoSize: CGSize(width: 820, height: 120),
        contentHeight: nil,
        artworkHeight: 820,
        alignsContentToBottom: false,
        contentSpacing: EnglobedDesign.space16,
        metadataAdditionalTopSpacing: 0,
        actionsAdditionalTopSpacing: 0,
        actionSpacing: EnglobedDesign.space16,
        summaryLineSpacing: 0,
        metadataLineLimit: nil,
        usesLongGradient: false
    )

    static let film = HeroHeaderMetrics(
        textWidth: 860,
        logoSize: CGSize(width: 700, height: 200),
        contentHeight: 800,
        artworkHeight: 920,
        alignsContentToBottom: true,
        contentSpacing: EnglobedDesign.space24,
        metadataAdditionalTopSpacing: 8,
        actionsAdditionalTopSpacing: EnglobedDesign.space24,
        actionSpacing: EnglobedDesign.space24,
        summaryLineSpacing: 8,
        metadataLineLimit: 1,
        usesLongGradient: true
    )

    static let series = HeroHeaderMetrics(
        textWidth: 860,
        logoSize: CGSize(width: 700, height: 200),
        contentHeight: 640,
        artworkHeight: 760,
        alignsContentToBottom: true,
        contentSpacing: EnglobedDesign.space24,
        metadataAdditionalTopSpacing: 8,
        actionsAdditionalTopSpacing: EnglobedDesign.space24,
        actionSpacing: EnglobedDesign.space24,
        summaryLineSpacing: 8,
        metadataLineLimit: 1,
        usesLongGradient: true
    )
}
