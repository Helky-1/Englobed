import SwiftUI

struct RefontePageTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(EnglobedDesign.font(.title2, .bold))
            .foregroundStyle(EnglobedDesign.primaryText)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, EnglobedDesign.space24)
    }
}

#if DEBUG
#Preview("Titre") {
    RefontePageTitle(text: RefonteDemoData.discover)
        .padding()
        .background(EnglobedDesign.background)
}

#Preview("Titre long") {
    RefontePageTitle(text: RefonteDemoData.longTitle)
        .padding()
        .background(EnglobedDesign.background)
}
#endif
