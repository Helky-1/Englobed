import SwiftUI

/// A cast member: a round picture, their name and role.
struct PersonCard: View {
    let person: Person
    let url: URL?

    var body: some View {
        VStack(spacing: Theme.px(8)) {
            ZStack {
                Circle().fill(Theme.gray900)
                Text(initials).font(Theme.font(Theme.lg, .semibold)).foregroundStyle(Theme.gray400)
                if let url {
                    CachedImage(url: url) { phase in
                        if case .success(let image) = phase { image.resizable().aspectRatio(contentMode: .fill) }
                    }
                }
            }
            .frame(width: Theme.px(96), height: Theme.px(96))
            .clipShape(Circle())
            .overlay {
                Circle().stroke(.white.opacity(0.1), lineWidth: Theme.px(1))
            }
            Text(person.name ?? "")
                .font(Theme.font(Theme.xs, .medium))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.center)
            if let role = person.role, !role.isEmpty {
                Text(role)
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(width: Theme.px(120))
        .accessibilityElement(children: .combine)
    }

    private var initials: String {
        (person.name ?? "").split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}
