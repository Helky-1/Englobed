import SwiftUI

struct Shelf<Content: View>: View {
    let title: String
    let isEmpty: Bool
    let emptyMessage: String
    let emptyActionTitle: String?
    let emptyAction: (() -> Void)?
    @ViewBuilder let content: () -> Content

    init(
        title: String,
        isEmpty: Bool = false,
        emptyMessage: String,
        emptyActionTitle: String? = nil,
        emptyAction: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.isEmpty = isEmpty
        self.emptyMessage = emptyMessage
        self.emptyActionTitle = emptyActionTitle
        self.emptyAction = emptyAction
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            Text(title)
                .font(EnglobedTheme.Design.font(.headline, .bold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            if isEmpty {
                EnglobedMessageStateView(
                    kind: .empty,
                    message: emptyMessage,
                    actionTitle: emptyActionTitle,
                    onAction: emptyAction
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: EnglobedTheme.Design.columnSpacing) {
                        content()
                    }
                    .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
                    .padding(.vertical, EnglobedTheme.Design.focusReserve)
                }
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
