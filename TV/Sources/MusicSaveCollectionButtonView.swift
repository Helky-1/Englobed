import SwiftUI
import YouTubeMusicKit

struct MusicSaveCollectionButtonView: View {
    let ref: MusicCollectionRef
    let page: MusicCollectionPage?
    let isPreview: Bool

    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var isWriting = false
    @State private var showsFailure = false
    @State private var writeGeneration = 0

    private var isSupported: Bool {
        ref.kind == .album || ref.kind == .playlist || ref.kind == .artist
    }

    private var title: String {
        let pageTitle = page?.title ?? ""
        return pageTitle.isEmpty ? ref.title : pageTitle
    }

    private var canSave: Bool {
        !isPreview && page != nil && isSupported
            && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var isSaved: Bool {
        YouTubeMusicSavedCollectionPolicy.contains(ref.browseID, in: localData.savedCollections)
    }

    private var kindCount: Int {
        YouTubeMusicSavedCollectionPolicy.count(of: ref.kind, in: localData.savedCollections)
    }

    private var isAtLimit: Bool {
        !isSaved && kindCount >= YouTubeMusicSavedCollectionPolicy.limitPerKind
    }

    var body: some View {
        if canSave {
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                SectionPills(
                    items: [
                        SectionPills.Item(
                            id: "save-collection",
                            title: isSaved ? L("Remove from library") : L("Save to library"),
                            isEnabled: !isWriting && !isAtLimit,
                            accessorySystemImage: isSaved ? "checkmark" : "plus"
                        )
                    ],
                    selectedID: isSaved ? "save-collection" : nil,
                    onSelect: { _ in writeGeneration &+= 1 }
                )

                if isAtLimit {
                    Text(L("You can save up to 50 collections of each type on this Apple TV."))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if showsFailure {
                    Text(L("This local change couldn't be saved. Try again."))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .focusSection()
            .task(id: ref.browseID) {
                await localData.load()
            }
            .task(id: writeGeneration) {
                guard writeGeneration > 0 else { return }
                await toggle()
            }
        }
    }

    private func toggle() async {
        isWriting = true
        showsFailure = false
        defer { isWriting = false }

        await localData.load()
        let entry = YouTubeMusicSavedCollection(
            browseID: ref.browseID,
            title: title,
            kind: ref.kind,
            params: ref.params,
            subtitle: page?.subtitle ?? ref.subtitle,
            thumbnailURL: page?.thumbnailURL ?? ref.thumbnailURL,
            addedAt: Date.now.timeIntervalSince1970
        )
        let baseline = localData.savedCollections
        guard let expected = YouTubeMusicSavedCollectionPolicy.toggling(
            entry,
            in: baseline
        ) else {
            showsFailure = true
            return
        }
        let write = localData.update { snapshot in
            guard snapshot.savedCollections == baseline else { return }
            snapshot.savedCollections = expected
        }
        await write.value
        if localData.lastOperationFailed || localData.savedCollections != expected {
            showsFailure = true
        }
    }
}
