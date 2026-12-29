import SwiftUI

struct SectionHeader: View {
    let title: String?
    let note: String?
    let accessory: AnyView?
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat

    init(
        _ title: String,
        accessory: AnyView? = nil,
        horizontalPadding: CGFloat = 0,
        verticalPadding: CGFloat = 0
    ) {
        self.title = title
        self.note = nil
        self.accessory = accessory
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
    }

    init(
        title: String?,
        note: String?,
        horizontalPadding: CGFloat = 0,
        verticalPadding: CGFloat = 0
    ) {
        self.title = title
        self.note = note
        self.accessory = nil
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
    }

    @ViewBuilder
    var body: some View {
        if title != nil || note != nil {
            VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                if let title {
                    HStack(alignment: .firstTextBaseline) {
                        Text(title)
                            .font(EnglobedDesign.font(.headline, .bold))
                            .foregroundStyle(EnglobedDesign.primaryText)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        if let accessory {
                            Spacer(minLength: EnglobedDesign.space24)
                            accessory
                        }
                    }
                }
                if let note {
                    Text(note)
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
        } else {
            EmptyView()
        }
    }
}

#if DEBUG
#Preview("Titre et accessoire") {
    SectionHeader(
        RefonteDemoData.cards,
        accessory: AnyView(Text(RefonteDemoData.more))
    )
    .padding()
    .background(EnglobedDesign.background)
}

#Preview("Titre et note") {
    SectionHeader(
        title: RefonteDemoData.cards,
        note: RefonteDemoData.sampleSubtitle,
        horizontalPadding: EnglobedDesign.space24,
        verticalPadding: EnglobedDesign.space16
    )
    .background(EnglobedDesign.background)
}
#endif
