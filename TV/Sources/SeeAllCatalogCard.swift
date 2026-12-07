import EnglobeDCore
import SwiftUI

struct SeeAllCatalogCard: View {
    let catalog: StremioCatalogRef
    var wide = false

    private var size: CGSize {
        wide ? WideCard.size : CGSize(width: Theme.px(168), height: Theme.px(252))
    }

    var body: some View {
        NavigationLink(value: Route.catalog(catalog)) {
            SeeAllFace(name: catalog.title)
                .frame(width: size.width, height: size.height)
        }
        .buttonStyle(CardStyle())
    }
}

private struct SeeAllFace: View {
    @Environment(\.isFocused) private var focused
    let name: String

    var body: some View {
        VStack(spacing: Theme.px(12)) {
            ZStack {
                Circle().fill(focused ? Color.white : Color.white.opacity(0.1))
                Image(systemName: "arrow.right")
                    .font(Theme.symbol(18, weight: .semibold))
                    .foregroundStyle(focused ? Color.black : Color.white)
            }
            .frame(width: Theme.px(48), height: Theme.px(48))
            VStack(spacing: Theme.px(2)) {
                Text(L("See all")).font(Theme.font(Theme.sm, .semibold))
                Text(name)
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, Theme.px(12))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white.opacity(focused ? 0.08 : 0.04), in: .rect(cornerRadius: Theme.px(8)))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.px(8))
                .stroke(Color.white.opacity(0.08), lineWidth: Theme.px(1))
        }
    }
}
