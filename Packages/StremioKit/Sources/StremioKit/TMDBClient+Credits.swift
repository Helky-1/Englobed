import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension LiveTMDBService {
    static let recommendationResolutionConcurrency = 4

    static var movieDetailQuery: [String: String] {
        [
            "language": Self.language,
            "append_to_response": "credits,release_dates,recommendations",
        ]
    }

    struct CreditsResponse: Decodable {
        var cast: [CreditCast]?
        var crew: [CreditCrew]?
    }

    struct CreditCast: Decodable {
        var name: String?
        var original_name: String?
        var character: String?
        var profile_path: String?
    }

    struct CreditCrew: Decodable {
        var name: String?
        var job: String?
        var department: String?
    }

    struct ReleaseDatesResponse: Decodable {
        var results: [ReleaseDateCountry]?
    }

    struct ReleaseDateCountry: Decodable {
        var iso_3166_1: String?
        var release_dates: [ReleaseDate]?
    }

    struct ReleaseDate: Decodable {
        var certification: String?
        var type: Int?
    }

    struct RecommendationsResponse: Decodable {
        var results: [RecommendationHit]?
    }

    struct RecommendationHit: Decodable {
        var id: Int?
        var media_type: String?
        var title: String?
        var name: String?
        var overview: String?
        var poster_path: String?
        var backdrop_path: String?
        var release_date: String?
        var first_air_date: String?
        var vote_average: Double?
    }

    struct ProductionCountry: Decodable {
        var name: String?
    }

    struct ExternalIDsResponse: Decodable {
        var imdb_id: String?
    }

    func applyMovieCredits(from detail: MovieDetail, to display: inout TMDBDisplay) {
        let crew = detail.credits?.crew ?? []
        display.directors = uniqueNames(crew.filter { crewMember in
            crewMember.job?.caseInsensitiveCompare("Director") == .orderedSame
        }.map(\.name))
        display.writers = uniqueNames(crew.filter { crewMember in
            let department = crewMember.department?.lowercased()
            let job = crewMember.job?.lowercased()
            return department == "writing" || job == "writer" || job == "screenplay" || job == "story"
        }.map(\.name))
        display.actors = cleanedActors(detail.credits?.cast)
        display.officialRating = classification(from: detail.release_dates)
        display.releaseDate = nonEmpty(detail.release_date)
        display.country = uniqueNames((detail.production_countries ?? []).map(\.name))?.joined(separator: ", ")
        display.originalTitle = nonEmpty(detail.original_title)
        display.recommendations = cleanedRecommendations(detail.recommendations)
    }

    public func recommendations(stremioID: String, type: String) async -> [TMDBRecommendation] {
        guard let display = await enrich(stremioID: stremioID, type: type),
              let candidates = display.recommendations,
              !candidates.isEmpty,
              let token = tokenProvider(), !token.isEmpty
        else { return [] }

        let rows = Array(candidates.prefix(12))
        var resolved = [TMDBRecommendation?](repeating: nil, count: rows.count)
        var start = 0
        while start < rows.count, !Task.isCancelled {
            let end = min(start + Self.recommendationResolutionConcurrency, rows.count)
            let batch = Array(rows[start..<end])
            let resolvedBatch = await withTaskGroup(of: (Int, TMDBRecommendation?).self) { group -> [(Int, TMDBRecommendation?)] in
                for (offset, recommendation) in batch.enumerated() {
                    let index = start + offset
                    group.addTask {
                        guard !Task.isCancelled else { return (index, nil) }
                        if Self.imdbID(from: recommendation.id) != nil {
                            return (index, recommendation)
                        }
                        let mediaType = recommendation.type == "series" ? "tv" : "movie"
                        do {
                            let ids: ExternalIDsResponse = try await self.get(
                                path: "/3/\(mediaType)/\(recommendation.tmdbID)/external_ids",
                                query: [:],
                                token: token
                            )
                            return (index, Self.resolvedRecommendation(recommendation, imdbID: ids.imdb_id))
                        } catch {
                            return (index, nil)
                        }
                    }
                }
                var batchRows: [(Int, TMDBRecommendation?)] = []
                for await row in group {
                    batchRows.append(row)
                }
                return batchRows
            }
            for (index, recommendation) in resolvedBatch {
                resolved[index] = recommendation
            }
            start = end
        }
        return resolved.compactMap { $0 }
    }

    static func resolvedRecommendation(
        _ recommendation: TMDBRecommendation,
        imdbID: String?
    ) -> TMDBRecommendation? {
        guard let resolvedID = Self.imdbID(from: imdbID ?? "") else { return nil }
        var resolved = recommendation
        resolved.id = resolvedID
        return resolved
    }

    private func cleanedActors(_ cast: [CreditCast]?) -> [TMDBCreditPerson]? {
        let actors = (cast ?? []).compactMap { hit -> TMDBCreditPerson? in
            guard let name = Self.creditDisplayName(name: hit.name, originalName: hit.original_name) else {
                return nil
            }
            return TMDBCreditPerson(
                name: name,
                role: nonEmpty(hit.character),
                imageURL: Self.imageURL(hit.profile_path, size: "w185")
            )
        }.prefix(15)
        return actors.isEmpty ? nil : Array(actors)
    }

    static func creditDisplayName(name: String?, originalName: String?) -> String? {
        let cleanedName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedOriginal = originalName?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let cleanedName, !cleanedName.isEmpty else {
            guard let cleanedOriginal, !cleanedOriginal.isEmpty else { return nil }
            return cleanedOriginal
        }
        guard containsNonLatinScript(cleanedName),
              let cleanedOriginal,
              !cleanedOriginal.isEmpty,
              containsLatinScript(cleanedOriginal)
        else { return cleanedName }
        return cleanedOriginal
    }

    private static func containsNonLatinScript(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x0370...0x03FF, 0x0400...0x052F, 0x0530...0x058F, 0x0590...0x05FF,
                 0x0600...0x06FF, 0x0750...0x077F, 0x0900...0x097F, 0x3040...0x30FF,
                 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF:
                return true
            default:
                return false
            }
        }
    }

    private static func containsLatinScript(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x0041...0x005A, 0x0061...0x007A, 0x00C0...0x024F:
                return true
            default:
                return false
            }
        }
    }

    private func cleanedRecommendations(_ response: RecommendationsResponse?) -> [TMDBRecommendation]? {
        let recommendations = (response?.results ?? []).compactMap { hit -> TMDBRecommendation? in
            guard let id = hit.id,
                  let title = nonEmpty(hit.title ?? hit.name)
            else { return nil }
            let date = hit.release_date ?? hit.first_air_date
            return TMDBRecommendation(
                id: "tmdb:\(id)",
                tmdbID: id,
                type: hit.media_type?.lowercased() == "tv" ? "series" : "movie",
                title: title,
                overview: nonEmpty(hit.overview),
                posterURL: Self.imageURL(hit.poster_path, size: "w500"),
                backdropURL: Self.imageURL(hit.backdrop_path, size: "w1280"),
                year: date.flatMap { Int($0.prefix(4)) },
                rating: hit.vote_average.flatMap { $0 > 0 ? $0 : nil }
            )
        }.prefix(12)
        return recommendations.isEmpty ? nil : Array(recommendations)
    }

    private func classification(from response: ReleaseDatesResponse?) -> String? {
        let results = response?.results ?? []
        let france = results.first { $0.iso_3166_1?.uppercased() == "FR" }
        let unitedStates = results.first { $0.iso_3166_1?.uppercased() == "US" }
        return certification(in: france) ?? certification(in: unitedStates)
    }

    private func certification(in country: ReleaseDateCountry?) -> String? {
        let rows = country?.release_dates ?? []
        if let theatrical = rows.first(where: { $0.type == 3 }).flatMap({ nonEmpty($0.certification) }) {
            return theatrical
        }
        return rows.compactMap { nonEmpty($0.certification) }.first
    }

    private func uniqueNames(_ names: [String?]) -> [String]? {
        var seen = Set<String>()
        let cleaned = names.compactMap { nonEmpty($0) }.filter { seen.insert($0.lowercased()).inserted }
        return cleaned.isEmpty ? nil : cleaned
    }
}
