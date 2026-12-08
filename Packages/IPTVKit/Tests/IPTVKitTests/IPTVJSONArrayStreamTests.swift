import Foundation
import Testing
@testable import IPTVKit

@Suite("IPTVJSONArrayStream")
struct IPTVJSONArrayStreamTests {
    struct Row: Decodable, Equatable {
        var id: Int
        var name: String
    }

    @Test("Décode un tableau d’objets")
    func decodeSimpleArray() throws {
        let json = Data(#"[{"id":1,"name":"A"},{"id":2,"name":"B"}]"#.utf8)
        let rows: [Row] = try IPTVJSONArrayStream.decodeData(json)
        #expect(rows == [Row(id: 1, name: "A"), Row(id: 2, name: "B")])
    }

    @Test("Tableau vide")
    func emptyArray() throws {
        let rows: [Row] = try IPTVJSONArrayStream.decodeData(Data("[]".utf8))
        #expect(rows.isEmpty)
    }

    @Test("Accolades dans une chaîne ne cassent pas le nesting")
    func bracesInsideString() throws {
        // `}"},` : `}` dans la valeur, puis fin de chaîne, puis fin d’objet.
        let json = Data(#"[{"id":1,"name":"a}b{c}"},{"id":2,"name":"ok"}]"#.utf8)
        let rows: [Row] = try IPTVJSONArrayStream.decodeData(json)
        #expect(rows.count == 2)
        let expected = "a" + "}b{" + "c}"
        #expect(rows[0].name == expected)
    }

    @Test("Chunks successifs")
    func chunkedFeed() throws {
        var stream = IPTVJSONArrayStream()
        var rows: [Row] = []
        let decoder = JSONDecoder()
        // Ne pas terminer un raw `#""#` sur `"` (le `"#` closer mangerait le guillemet).
        let parts = [#"[{"id":1,"# + "\"", #"name":"A"},{"id":2,"name":"B"}]"#]
        for part in parts {
            try stream.append(Data(part.utf8)) { record in
                rows.append(try decoder.decode(Row.self, from: record))
            }
        }
        try stream.finish()
        #expect(rows.count == 2)
        #expect(rows.map(\.name) == ["A", "B"])
    }

    @Test("JSON objet (pas un tableau) → malformed")
    func rejectsObjectRoot() {
        #expect(throws: IPTVJSONArrayStream.StreamError.malformed) {
            let _: [Row] = try IPTVJSONArrayStream.decodeData(Data(#"{"id":1}"#.utf8))
        }
    }
}
