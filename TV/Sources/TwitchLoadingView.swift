import SwiftUI

struct TwitchLoadingView: View {
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedDesign.space40) {
                shelf(title: L("Following"), style: .videoCard, width: EnglobedDesign.gridWidth4, count: 4)
                shelf(title: L("Trending"), style: .videoCard, width: EnglobedDesign.gridWidth4, count: 4)
                shelf(title: L("Categories"), style: .poster, width: EnglobedDesign.gridWidth6, count: 6)
            }
            .padding(.bottom, EnglobedDesign.space40)
        }
        .scrollDisabled(true)
        .accessibilityLabel(Text(L("Loading Twitch…")))
    }

    private func shelf(
        title: String,
        style: EnglobedSkeletonView.Style,
        width: CGFloat,
        count: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            Text(title)
                .font(EnglobedDesign.font(.headline, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: EnglobedDesign.columnSpacing) {
                ForEach(0..<count, id: \.self) { _ in
                    EnglobedSkeletonView(style: style, width: width)
                }
            }
            .padding(.vertical, EnglobedDesign.space24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
