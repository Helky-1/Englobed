import Foundation

public enum YouTubeInnerTubeLocalePolicy: Sendable {
    public static func make(
        appLanguage: String?,
        deviceRegion: String?,
        systemLanguage: String? = nil
    ) -> YouTubeInnerTubeLocale {
        let app = languageTag(appLanguage)
        let system = languageTag(systemLanguage)
        let fallback = YouTubeInnerTubeLocale.localFallback
        return YouTubeInnerTubeLocale(
            hl: app?.hl ?? system?.hl ?? fallback.hl,
            gl: region(deviceRegion) ?? app?.region ?? system?.region ?? fallback.gl
        )
    }

    private static func region(_ identifier: String?) -> String? {
        guard let identifier else { return nil }
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if regionCodes.contains(trimmed) { return trimmed }
        return languageTag(trimmed)?.region
    }

    private static func languageTag(_ identifier: String?) -> LanguageTag? {
        guard let identifier else { return nil }
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("_"),
              !trimmed.hasPrefix("-"),
              !trimmed.hasSuffix("-"),
              !trimmed.contains("--"),
              trimmed.utf8.allSatisfy({ byte in
                  (65...90).contains(byte) || (97...122).contains(byte)
                      || (48...57).contains(byte) || byte == 45
              })
        else { return nil }
        let components = trimmed.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        guard let rawLanguage = components.first else { return nil }
        let language = rawLanguage.lowercased()
        guard (2...3).contains(language.count),
              language.allSatisfy(\.isLetter),
              language != "und",
              language.count == 3 || languageCodes.contains(language)
        else { return nil }
        var index = 1
        var script: String?
        if components.indices.contains(index), components[index].count == 4,
           components[index].allSatisfy(\.isLetter) {
            let value = components[index]
            script = value.prefix(1).uppercased() + value.dropFirst().lowercased()
            index += 1
        }
        var region: String?
        if components.indices.contains(index) {
            let candidate = components[index].uppercased()
            if candidate.count == 2, candidate.allSatisfy(\.isLetter), regionCodes.contains(candidate) {
                region = candidate
                index += 1
            }
        }
        guard components[index...].allSatisfy({ component in
            (1...8).contains(component.count) && component.allSatisfy({ $0.isLetter || $0.isNumber })
        }) else { return nil }
        return LanguageTag(language: language, script: script, region: region)
    }

    private static let languageCodes = Set(
        "aa ab ae af ak am an ar as av ay az ba be bg bh bi bm bn bo br bs ca ce ch co cr cs cu cv cy da de dv dz ee el en eo es et eu fa ff fi fj fo fr fy ga gd gl gn gu gv ha he hi ho hr ht hu hy hz ia id ie ig ii ik io is it iu ja jv ka kg ki kj kk kl km kn ko kr ks ku kv kw ky la lb lg li ln lo lt lu lv mg mh mi mk ml mn mr ms mt my na nb nd ne ng nl nn no nr nv ny oc oj om or os pa pi pl ps pt qu rm rn ro ru rw sa sc sd se sg si sk sl sm sn so sq sr ss st su sv sw ta te tg th ti tk tl tn to tr ts tt tw ty ug uk ur uz ve vi vo wa wo xh yi yo za zh zu".split(separator: " ").map(String.init)
    )

    private static let regionCodes = Set(
        "AD AE AF AG AI AL AM AO AQ AR AS AT AU AW AX AZ BA BB BD BE BF BG BH BI BJ BL BM BN BO BQ BR BS BT BV BW BY BZ CA CC CD CF CG CH CI CK CL CM CN CO CR CU CV CW CX CY CZ DE DJ DK DM DO DZ EC EE EG EH ER ES ET FI FJ FK FM FO FR GA GB GD GE GF GG GH GI GL GM GN GP GQ GR GS GT GU GW GY HK HM HN HR HT HU ID IE IL IM IN IO IQ IR IS IT JE JM JO JP KE KG KH KI KM KN KP KR KW KY KZ LA LB LC LI LK LR LS LT LU LV LY MA MC MD ME MF MG MH MK ML MM MN MO MP MQ MR MS MT MU MV MW MX MY MZ NA NC NE NF NG NI NL NO NP NR NU NZ OM PA PE PF PG PH PK PL PM PN PR PS PT PW PY QA RE RO RS RU RW SA SB SC SD SE SG SH SI SJ SK SL SM SN SO SR SS ST SV SX SY SZ TC TD TF TG TH TJ TK TL TM TN TO TR TT TV TW TZ UA UG UM US UY UZ VA VC VE VG VI VN VU WF WS YE YT ZA ZM ZW".split(separator: " ").map(String.init)
    )

    private struct LanguageTag {
        let language: String
        let script: String?
        let region: String?

        var hl: String {
            script.map { language + "-" + $0 } ?? language
        }
    }
}
