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
    @ViewBuilder let content: () -> Content

    init(
        title: String,
        isEmpty: Bool = false,
        emptyMessage: String,
        emptyActionTitle: String? = nil,
        emptyAction: (() -> Void)? = nil,
        accessory: AnyView? = nil,
        titleSpacing: CGFloat = EnglobedTheme.Design.space24,
        verticalPadding: CGFloat = EnglobedTheme.Design.space24,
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
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: titleSpacing) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(EnglobedTheme.Design.font(.headline, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: EnglobedTheme.Design.space24)
                if let accessory {
                    accessory
                }
            }
            if isEmpty {
                EnglobedMessageStateView(
                    kind: .empty,
                    message: emptyMessage,
                    actionTitle: emptyActionTitle,
                    onAction: emptyAction
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: EnglobedTheme.Design.columnSpacing) {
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
    .background(EnglobedTheme.Design.background)
}

#Preview("Accessoire") {
    Shelf(
        title: RefonteDemoData.cards,
        emptyMessage: RefonteDemoData.empty,
        accessory: AnyView(Text(RefonteDemoData.more))
    ) {
        MediaCard(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, action: {})
    }
    .background(EnglobedTheme.Design.background)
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
    .background(EnglobedTheme.Design.background)
}
#endif
