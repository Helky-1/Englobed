import SwiftUI
import YouTubeKit

struct YouTubeDiagnosticPanel: View {
    let done: () -> Void

    @State private var diagnostic: YouTubeDiagnosticSnapshot?
    @State private var configuration: YouTubeConfigurationSnapshot?
    @State private var journal: [YouTubeDiagnosticLogEntry] = []
    @State private var refreshing = false
    @State private var showsQR = false
    @State private var qrImage: UIImage?
    @Namespace private var panelScope

    private var report: String {
        guard let configuration else { return L("Loading diagnostic…") }
        return YouTubeDiagnosticReport.text(
            diagnostic: diagnostic,
            currentConfiguration: configuration,
            journal: journal
        )
    }

    var body: some View {
        SettingsPanel(done: exit, usesGlass: false, maxWidth: 1200) {
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                HStack(spacing: EnglobedTheme.Design.space16) {
                    Text(L("YouTube diagnostic"))
                        .font(EnglobedTheme.Design.font(.headline, .bold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                    Spacer(minLength: 0)
                    if refreshing || configuration == nil { ProgressView() }
                    Button(L("Close"), action: done)
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                }
                HStack(spacing: EnglobedTheme.Design.space16) {
                    Button(L("Refresh configuration"), action: refresh)
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent))
                        .disabled(refreshing || configuration == nil)
                    Button(L("QR code"), action: showQR)
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                        .disabled(configuration == nil)
                    Button(L("Clear"), action: clearJournal)
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                        .disabled(journal.isEmpty && diagnostic == nil)
                }
                if showsQR {
                    YouTubeDiagnosticQRContent(
                        image: qrImage,
                        isTruncated: report.utf8.count > YouTubeDiagnosticQRCode.maximumByteCount,
                        retry: showQR
                    )
                } else {
                    DiagnosticLogScroll(text: report)
                        .prefersDefaultFocus(true, in: panelScope)
                }
            }
            .frame(maxWidth: 1120, maxHeight: 760)
        }
        .focusScope(panelScope)
        .task(id: "youtube-diagnostic") { await reload() }
    }

    private func reload() async {
        configuration = await YouTube.configurationSnapshot()
        diagnostic = YouTube.diagnosticSnapshot()
        journal = YouTubeDiagnosticsStore.shared.logEntries()
    }

    private func refresh() {
        Task {
            refreshing = true
            configuration = await YouTube.refreshConfiguration()
            diagnostic = YouTube.diagnosticSnapshot()
            journal = YouTubeDiagnosticsStore.shared.logEntries()
            refreshing = false
        }
    }

    private func clearJournal() {
        YouTubeDiagnosticsStore.shared.clear()
        diagnostic = nil
        journal = []
        showsQR = false
        qrImage = nil
    }

    private func showQR() {
        qrImage = YouTubeDiagnosticQRCode.image(for: report)
        showsQR = true
    }

    private func exit() {
        if showsQR {
            showsQR = false
            qrImage = nil
        } else {
            done()
        }
    }
}
