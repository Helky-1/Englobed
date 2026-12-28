import SwiftUI
import UIKit
import YouTubeMusicKit

enum YouTubeLocalDataTransferMode: Equatable {
    case export
    case `import`
}

struct YouTubeLocalDataTransferPanel: View {
    let mode: YouTubeLocalDataTransferMode
    var onDone: () -> Void = {}

    @State private var server = LocalPairingServer()
    @State private var qr: UIImage?
    @State private var status = ""
    @State private var pendingImport: YouTubeLocalSnapshot?
    @State private var showingImportConfirmation = false
    @State private var isWorking = false
    @State private var canRetry = false

    var body: some View {
        SettingsPanel(done: dismiss, showsClose: true) {
            VStack(spacing: EnglobedTheme.Design.space24) {
                Text(title)
                    .font(EnglobedTheme.Design.font(.title3, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("Scan this QR with your phone on the same Wi-Fi. The session expires after 3 minutes."))
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 800)
                    .fixedSize(horizontal: false, vertical: true)
                SettingsQRCodeView(
                    image: qr,
                    url: nil,
                    code: nil,
                    showsLoading: isWorking
                )
                if !status.isEmpty {
                    Text(status)
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(Text(status))
                }
                if let error = server.lastError {
                    ErrorText(text: error)
                }
                if canRetry {
                    Button(L("Retry")) {
                        Task { @MainActor in await prepare() }
                    }
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .padding(.vertical, EnglobedTheme.Design.space8)
                    .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent))
                }
            }
        }
        .task(id: mode) {
            await prepare()
        }
        .onChange(of: server.pairURL?.absoluteString) { _, _ in
            refreshQR()
        }
        .onDisappear {
            server.stop()
        }
        .alert(L("Import local data?"), isPresented: $showingImportConfirmation) {
            Button(L("Cancel"), role: .cancel) {
                pendingImport = nil
                status = ""
                canRetry = true
            }
            Button(L("Import and replace"), role: .destructive) {
                guard let snapshot = pendingImport else { return }
                pendingImport = nil
                Task { @MainActor in await performImport(snapshot) }
            }
        } message: {
            Text(L("This replaces all current YouTube and YouTube Music local data. Cancel keeps the existing data."))
        }
    }

    private var title: String {
        switch mode {
        case .export: return L("Export YouTube data")
        case .import: return L("Import YouTube data")
        }
    }

    @MainActor
    private func prepare() async {
        server.stop()
        qr = nil
        pendingImport = nil
        showingImportConfirmation = false
        canRetry = false
        isWorking = true
        status = L("Preparing local transfer…")
        defer { isWorking = false }

        switch mode {
        case .export:
            guard let snapshot = await YouTubeLocalDataCenter.shared.snapshotForTransfer() else {
                status = L("Local data couldn't be loaded.")
                canRetry = true
                return
            }
            do {
                let data = try YouTubeLocalDataTransfer.encode(snapshot)
                server.startYouTubeDataExport(data) {
                    status = L("Export complete.")
                }
                guard server.isRunning else {
                    status = L("Error: %@", server.lastError ?? L("Unknown"))
                    canRetry = true
                    return
                }
                status = L("Waiting for the phone…")
                refreshQR()
            } catch {
                status = L("Export failed. The backup is limited to 1 MB.")
                canRetry = true
            }
        case .import:
            server.startYouTubeDataImport { snapshot in
                pendingImport = snapshot
                showingImportConfirmation = true
                status = L("Confirm the import on Apple TV.")
            }
            guard server.isRunning else {
                status = L("Import failed. Your existing data was kept.")
                canRetry = true
                return
            }
            status = L("Waiting for the phone…")
            refreshQR()
        }
    }

    @MainActor
    private func performImport(_ snapshot: YouTubeLocalSnapshot) async {
        isWorking = true
        canRetry = false
        status = L("Importing…")
        let succeeded = await YouTubeLocalDataCenter.shared.replaceForTransfer(with: snapshot)
        isWorking = false
        guard succeeded else {
            status = L("Import failed. Your existing data was kept.")
            canRetry = true
            return
        }
        status = L("Import complete.")
        onDone()
    }

    @MainActor
    private func dismiss() {
        server.stop()
        pendingImport = nil
        showingImportConfirmation = false
        onDone()
    }

    private func refreshQR() {
        guard let link = server.pairURL?.absoluteString else {
            qr = nil
            return
        }
        qr = QRCodeImage.make(from: link)
    }
}
