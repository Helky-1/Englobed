import SwiftUI

struct RefontePageTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(EnglobedTheme.Design.font(.title2, .bold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, EnglobedTheme.Design.space24)
    }
}

#if DEBUG
#Preview("Titre") {
    RefontePageTitle(text: RefonteDemoData.discover)
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Titre long") {
    RefontePageTitle(text: RefonteDemoData.longTitle)
        .padding()
        .background(EnglobedTheme.Design.background)
}
#endif
