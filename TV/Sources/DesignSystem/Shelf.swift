import SwiftUI

struct Shelf<Content: View>: View {
    let title: String
    let isEmpty: Bool
    let emptyMessage: String
    let emptyActionTitle: String?
    let emptyAction: (() -> Void)?
    let accessory: AnyView?
    let titleSpacing: CGFloat
    let verticalPadding: CGFloat
    let cardSpacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(
        title: String,
        isEmpty: Bool = false,
        emptyMessage: String,
        emptyActionTitle: String? = nil,
        emptyAction: (() -> Void)? = nil,
        accessory: AnyView? = nil,
        titleSpacing: CGFloat = EnglobedDesign.space24,
        verticalPadding: CGFloat = EnglobedDesign.space24,
        cardSpacing: CGFloat = EnglobedDesign.columnSpacing,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.isEmpty = isEmpty
        self.emptyMessage = emptyMessage
        self.emptyActionTitle = emptyActionTitle
        self.emptyAction = emptyAction
        self.accessory = accessory
        self.titleSpacing = titleSpacing
        self.verticalPadding = verticalPadding
        self.cardSpacing = cardSpacing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: titleSpacing) {
            SectionHeader(title, accessory: accessory)
            if isEmpty {
                EnglobedMessageStateView(
                    kind: .empty,
                    message: emptyMessage,
                    actionTitle: emptyActionTitle,
                    onAction: emptyAction
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: cardSpacing) {
                        content()
                    }
                    .padding(.vertical, verticalPadding)
                }
                .scrollClipDisabled()
            }
        }
    }
}

#if DEBUG
#Preview("Cartes") {
    Shelf(title: RefonteDemoData.cards, emptyMessage: RefonteDemoData.empty) {
        MediaCard(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, action: {})
        MediaCard(title: RefonteDemoData.secondTitle, subtitle: RefonteDemoData.sampleSubtitle, shape: .poster23, action: {})
        MediaCard(title: RefonteDemoData.thirdTitle, subtitle: RefonteDemoData.sampleSubtitle, shape: .square11, action: {})
    }
    .background(EnglobedDesign.background)
}

#Preview("Accessoire") {
    Shelf(
        title: RefonteDemoData.cards,
        emptyMessage: RefonteDemoData.empty,
        accessory: AnyView(Text(RefonteDemoData.more))
    ) {
        MediaCard(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, action: {})
    }
    .background(EnglobedDesign.background)
}

#Preview("Vide") {
    Shelf(
        title: RefonteDemoData.cards,
        isEmpty: true,
        emptyMessage: RefonteDemoData.empty,
        emptyActionTitle: RefonteDemoData.retry,
        emptyAction: {}
    ) {
        EmptyView()
    }
    .background(EnglobedDesign.background)
}
#endif
