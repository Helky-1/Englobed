import Foundation
import SwiftUI

extension DetailView {
    private struct InformationField: Hashable, Identifiable {
        let id: String
        let label: String
        let value: String
    }

    @ViewBuilder var informationSection: some View {
        let fields = informationFields
        if !fields.isEmpty {
            VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
                SectionHeader(L("Information"))
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 320), spacing: EnglobedDesign.space40)],
                    spacing: EnglobedDesign.space24
                ) {
                    ForEach(fields) { field in
                        VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                            Text(field.label)
                                .font(EnglobedDesign.font(.caption1, .semibold))
                                .foregroundStyle(EnglobedDesign.tertiaryText)
                                .lineLimit(1)
                            Text(field.value)
                                .font(EnglobedDesign.font(.body))
                                .foregroundStyle(EnglobedDesign.primaryText)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .focusable()
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .focusSection()
        }
    }

    private var informationFields: [InformationField] {
        var fields: [InformationField] = []
        if let value = informationNames(type: "Director") {
            fields.append(InformationField(id: "direction", label: L("Direction"), value: value))
        }
        if let value = informationNames(type: "Writer") {
            fields.append(InformationField(id: "writing", label: L("Writing"), value: value))
        }
        if let value = informationDate(shown.premiereDate) {
            fields.append(InformationField(id: "release", label: L("Release date"), value: value))
        }
        if let value = informationText(shown.originCountry) {
            fields.append(InformationField(id: "country", label: L("Country"), value: value))
        }
        if let value = informationText(shown.originalTitle) {
            fields.append(InformationField(id: "original-title", label: L("Original title"), value: value))
        }
        if let code = informationText(shown.originalLanguage) {
            fields.append(InformationField(
                id: "original-language",
                label: L("Original language"),
                value: languageName(code)
            ))
        }
        return fields
    }

    private func informationNames(type: String) -> String? {
        var seen = Set<String>()
        let names = (shown.people ?? []).filter { $0.type == type }.compactMap { person in
            informationText(person.name)
        }.filter { seen.insert($0.lowercased()).inserted }
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    private func informationDate(_ raw: String?) -> String? {
        guard let value = informationText(raw) else { return nil }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.calendar = Calendar(identifier: .gregorian)
        parser.timeZone = .current
        parser.dateFormat = "yyyy-MM-dd"
        let date = parser.date(from: value) ?? parseDate(value)
        return date?.formatted(
            .dateTime.day().month(.wide).year().locale(AppLanguage.locale)
        ) ?? value
    }

    private func informationText(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
