import SwiftUI

struct YouTubeDiagnosticQRContent: View {
    let image: UIImage?
    let isTruncated: Bool
    let retry: () -> Void

    @Namespace private var scope

    var body: some View {
        VStack(spacing: EnglobedDesign.space24) {
            if let image {
                SettingsQRCodeView(
                    image: image,
                    url: nil,
                    code: nil,
                    showsLoading: false,
                    accessibilityLabelText: L("Diagnostic journal QR code")
                )
                Text(L("Scan this code with a local QR reader."))
                    .font(EnglobedDesign.font(.body))
                    .foregroundStyle(EnglobedDesign.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if isTruncated {
                    Text(L("The QR code contains only the beginning of the redacted report."))
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(L("The QR code could not be created."))
                    .font(EnglobedDesign.font(.body, .semibold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                    .multilineTextAlignment(.center)
                Text(L("The redacted report is still available in the journal."))
                    .font(EnglobedDesign.font(.caption1))
                    .foregroundStyle(EnglobedDesign.tertiaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L("Retry"), action: retry)
                    .font(EnglobedDesign.font(.body, .semibold))
                    .padding(.horizontal, EnglobedDesign.space24)
                    .padding(.vertical, EnglobedDesign.space8)
                    .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent))
                    .prefersDefaultFocus(true, in: scope)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusScope(scope)
    }
}
