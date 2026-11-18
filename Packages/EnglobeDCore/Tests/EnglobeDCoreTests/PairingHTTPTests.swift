import Testing
@testable import EnglobeDCore

@Test func parseRequestLineExtractsMethodPathAndQuery() {
    let line = PairingHTTP.parseRequestLine(from: "GET /?k=ABC123 HTTP/1.1\r\nHost: 10.0.0.1\r\n\r\n")
    #expect(line.method == "GET")
    #expect(line.pathAndQuery == "/?k=ABC123")
    #expect(line.path == "/")
    #expect(PairingHTTP.queryValue("k", in: line.pathAndQuery) == "ABC123")
}

@Test func authorizeGETRequiresValidQueryToken() {
    #expect(PairingHTTP.authorizeGET(queryToken: nil, sessionToken: "SECRET1") == .forbidden(countAsInvalidToken: false))
    #expect(PairingHTTP.authorizeGET(queryToken: "", sessionToken: "SECRET1") == .forbidden(countAsInvalidToken: false))
    #expect(PairingHTTP.authorizeGET(queryToken: "WRONG", sessionToken: "SECRET1") == .forbidden(countAsInvalidToken: true))
    #expect(PairingHTTP.authorizeGET(queryToken: "SECRET1", sessionToken: "") == .forbidden(countAsInvalidToken: true))
    #expect(PairingHTTP.authorizeGET(queryToken: "SECRET1", sessionToken: "SECRET1") == .allowForm(token: "SECRET1"))
}

@Test func formURLEncodedContentTypeAcceptsCharset() {
    #expect(PairingHTTP.isFormURLEncoded(contentType: "application/x-www-form-urlencoded"))
    #expect(PairingHTTP.isFormURLEncoded(contentType: "application/x-www-form-urlencoded; charset=UTF-8"))
    #expect(PairingHTTP.isFormURLEncoded(contentType: "Application/X-WWW-Form-Urlencoded"))
    #expect(!PairingHTTP.isFormURLEncoded(contentType: nil))
    #expect(!PairingHTTP.isFormURLEncoded(contentType: "application/json"))
    #expect(!PairingHTTP.isFormURLEncoded(contentType: "text/plain"))
}

@Test func contentLengthAndFormParsing() {
    let headers = "POST /save HTTP/1.1\r\nContent-Length: 11\r\nContent-Type: application/x-www-form-urlencoded\r\n\r\n"
    #expect(PairingHTTP.contentLength(from: headers) == 11)
    #expect(PairingHTTP.contentType(from: headers) == "application/x-www-form-urlencoded")
    let form = PairingHTTP.parseForm("k=AB+C&token=eyJ")
    #expect(form["k"] == "AB C")
    #expect(form["token"] == "eyJ")
}

@Test func securityHeadersIncludeHardeningDirectives() {
    let names = Set(PairingHTTP.securityHeaders.map(\.0))
    #expect(names.contains("Cache-Control"))
    #expect(names.contains("Referrer-Policy"))
    #expect(names.contains("X-Content-Type-Options"))
    #expect(names.contains("Content-Security-Policy"))
}
