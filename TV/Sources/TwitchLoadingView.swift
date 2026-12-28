import SwiftUI

struct TwitchLoadingView: View {
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space40) {
                shelf(title: L("Following"), style: .videoCard, columnCount: 4)
                shelf(title: L("Trending"), style: .videoCard, columnCount: 4)
                shelf(title: L("Categories"), style: .poster, columnCount: 6)
            }
            .padding(.bottom, EnglobedTheme.Design.space40)
        }
        .scrollDisabled(true)
        .accessibilityLabel(Text(L("Loading Twitch…")))
    }

    private func shelf(
        title: String,
        style: EnglobedSkeletonView.Style,
        columnCount: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            Text(title)
                .font(EnglobedTheme.Design.font(.headline, .bold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: EnglobedTheme.Design.columnSpacing) {
                ForEach(0..<columnCount, id: \.self) { _ in
                    EnglobedSkeletonView(style: style, columnCount: columnCount)
                }
            }
            .padding(.vertical, EnglobedTheme.Design.space24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
