import SwiftUI
import UIKit

struct SettingsQRCodeView: View {
    let image: UIImage?
    let url: String?
    let code: String?
    var showsLoading = true
    var accessibilityLabelText: String? = nil

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(
        image: UIImage?,
        url: String?,
        code: String?,
        showsLoading: Bool = true,
        accessibilityLabelText: String? = nil
    ) {
        self.image = image
        self.url = url
        self.code = code
        self.showsLoading = showsLoading
        self.accessibilityLabelText = accessibilityLabelText
    }

    var body: some View {
        HStack(alignment: .center, spacing: EnglobedTheme.Design.space40) {
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: EnglobedTheme.Design.space16) {
                stepBadge(1)
                qrContent
            }
            if url != nil || code != nil {
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                    if let url {
                        HStack(alignment: .top, spacing: EnglobedTheme.Design.space16) {
                            stepBadge(2)
                            Text(url)
                                .font(EnglobedTheme.Design.font(.caption1))
                                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                                .frame(maxWidth: 600)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if let code {
                        HStack(alignment: .center, spacing: EnglobedTheme.Design.space16) {
                            stepBadge(url == nil ? 2 : 3)
                            Text(code)
                                .font(EnglobedTheme.Design.mono(.title2, .semibold))
                                .foregroundStyle(EnglobedTheme.Design.primaryText)
                                .monospacedDigit()
                                .tracking(6)
                                .padding(.horizontal, EnglobedTheme.Design.space24)
                                .padding(.vertical, EnglobedTheme.Design.space16)
                                .background(
                                    RoundedRectangle(
                                        cornerRadius: EnglobedTheme.Design.thumbnailRadius,
                                        style: .continuous
                                    )
                                    .fill(EnglobedTheme.Design.opaqueSurface)
                                )
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var qrContent: some View {
        if let image {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: 328, height: 328)
                .padding(EnglobedTheme.Design.space16)
                .background(
                    RoundedRectangle(
                        cornerRadius: EnglobedTheme.Design.thumbnailRadius,
                        style: .continuous
                    )
                    .fill(.white)
                )
                .accessibilityLabel(Text(accessibilityLabelText ?? L("QR code")))
        } else if showsLoading {
            ProgressView()
                .frame(width: 360, height: 360)
        } else {
            Color.clear
                .frame(width: 360, height: 360)
        }
    }

    private func stepBadge(_ number: Int) -> some View {
        Text("\(number)")
            .font(EnglobedTheme.Design.font(.caption1, .semibold))
            .foregroundStyle(reduceTransparency ? EnglobedDesign.onAccent : EnglobedDesign.primaryText)
            .frame(width: 40, height: 40)
            .background(Circle().fill(reduceTransparency ? EnglobedDesign.accent : EnglobedDesign.selection))
            .accessibilityHidden(true)
    }
}
