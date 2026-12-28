import SwiftUI

struct YouTubeDiagnosticQRContent: View {
    let image: UIImage?
    let isTruncated: Bool
    let retry: () -> Void

    @Namespace private var scope

    var body: some View {
        VStack(spacing: EnglobedTheme.Design.space24) {
            if let image {
                SettingsQRCodeView(
                    image: image,
                    url: nil,
                    code: nil,
                    showsLoading: false,
                    accessibilityLabelText: L("Diagnostic journal QR code")
                )
                Text(L("Scan this code with a local QR reader."))
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if isTruncated {
                    Text(L("The QR code contains only the beginning of the redacted report."))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(L("The QR code could not be created."))
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .multilineTextAlignment(.center)
                Text(L("The redacted report is still available in the journal."))
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L("Retry"), action: retry)
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .padding(.vertical, EnglobedTheme.Design.space8)
                    .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent))
                    .prefersDefaultFocus(true, in: scope)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusScope(scope)
    }
}
