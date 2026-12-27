import SwiftUI

extension SettingsView {
    @ViewBuilder var youtubeLocalBackupSettings: some View {
        section(
            L("YouTube local backup"),
            note: L("Export or import the complete YouTube and YouTube Music snapshot over the local network.")
        ) {
            row(L("Export YouTube data (QR)"), value: "") {
                presentation = .youtubeDataExport
            }
            row(L("Import YouTube data (QR)"), value: "") {
                presentation = .youtubeDataImport
            }
            note(L("The JSON file contains local viewing data. Keep it private."))
        }
    }
}
