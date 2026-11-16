import SwiftUI

/// Home snapshot kept at app scope so theme remounts / brief view teardown do not blank the screen.
@MainActor
final class HomeStore: ObservableObject {
    @Published var resume: [Item] = []
    @Published var nextUp: [Item] = []
    @Published var upcoming: [Item] = []
    @Published var channels: [Item] = []
    @Published var airing: [String: Item] = [:]
    @Published var libraries: [HomeRow] = []
    @Published var loading = true
    @Published var error: String?
    var catalogsLoadedAt: Date?
    var loadGeneration = 0

    var hasContent: Bool {
        !libraries.isEmpty || !resume.isEmpty || !nextUp.isEmpty
    }

    func clear() {
        loadGeneration += 1
        resume = []
        nextUp = []
        upcoming = []
        channels = []
        airing = [:]
        libraries = []
        loading = true
        error = nil
        catalogsLoadedAt = nil
    }
}
