import SwiftUI

struct VersionBadgeLine: View {
    let badges: [String]

    var body: some View {
        HStack(spacing: EnglobedDesign.space8) {
            ForEach(badges.prefix(5), id: \.self) { badge in
                QualityBadge(text: badge)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
