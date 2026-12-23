import SwiftUI

struct YouTubeDiagnosticQRContent: View {
    let image: UIImage?
    let isTruncated: Bool
    let retry: () -> Void

    @Namespace private var scope

    var body: some View {
        VStack(spacing: Theme.px(16)) {
            if let image {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Theme.px(320), height: Theme.px(320))
                    .focusable()
                    .prefersDefaultFocus(true, in: scope)
                    .accessibilityLabel(Text(L("Diagnostic journal QR code")))
                Text(L("Scan this code with a local QR reader."))
                    .font(Theme.font(Theme.base))
                if isTruncated {
                    Text(L("The QR code contains only the beginning of the redacted report."))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                }
            } else {
                Text(L("The QR code could not be created."))
                    .font(Theme.font(Theme.base, .semibold))
                Text(L("The redacted report is still available in the journal."))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray400)
                Button(L("Retry"), action: retry)
                    .buttonStyle(SoftPillStyle())
                    .prefersDefaultFocus(true, in: scope)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusScope(scope)
    }
}
