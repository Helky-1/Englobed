import SwiftUI

struct YouTubeInlineErrorView: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: Theme.px(16)) {
            Text(message)
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                .lineLimit(2)
            Button(L("Try again"), action: onRetry)
                .buttonStyle(SoftPillStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
