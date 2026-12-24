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
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(alignment: .leading, spacing: Theme.px(16)) {
                HStack(spacing: Theme.px(12)) {
                    Text(L("YouTube diagnostic"))
                        .font(Theme.font(Theme.xl, .semibold))
                    Spacer(minLength: 0)
                    if refreshing || configuration == nil { ProgressView() }
                    Button(L("Refresh configuration"), action: refresh)
                        .buttonStyle(SoftPillStyle())
                        .disabled(refreshing || configuration == nil)
                    Button(L("QR code"), action: showQR)
                        .buttonStyle(SoftPillStyle())
                        .disabled(configuration == nil)
                    Button(L("Clear"), action: clearJournal)
                        .buttonStyle(SoftPillStyle())
                        .disabled(journal.isEmpty && diagnostic == nil)
                    Button(L("Close"), action: done)
                        .buttonStyle(SoftPillStyle())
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
            .padding(Theme.px(28))
            .frame(maxWidth: Theme.px(1000), maxHeight: Theme.px(600))
            .background(
                RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                    .fill(Color(white: 17 / 255))
            )
        }
        .focusScope(panelScope)
        .task { await reload() }
        .onExitCommand(perform: exit)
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
