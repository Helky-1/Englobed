import SwiftUI

struct VersionsSkeletonList: View {
    var body: some View {
        ScrollView {
            LazyVStack(spacing: EnglobedDesign.space16) {
                ForEach(0..<4, id: \.self) { _ in
                    EnglobedSkeletonView(style: .row)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, EnglobedDesign.space24)
        }
        .scrollClipDisabled()
    }
}
