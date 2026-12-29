import Foundation
import Testing
@testable import EnglobeDCore

private let transferContentType = "multipart/form-data; boundary=englobed-boundary"

private func multipartData(_ components: [String]) -> Data {
    Data(components.joined().utf8)
}

private func transferBody(token: String = "ABC123", json: String = "{\"schemaVersion\":9}") -> Data {
    multipartData([
        "--englobed-boundary\r\n",
        "Content-Disposition: form-data; name=\"k\"\r\n\r\n",
        "\(token)\r\n",
        "--englobed-boundary\r\n",
        "Content-Disposition: form-data; name=\"file\"; filename=\"backup.json\"\r\n",
        "Content-Type: application/json\r\n\r\n",
        "\(json)\r\n",
        "--englobed-boundary--\r\n",
    ])
}

@Test func transferLimitsAreSeparateFromCredentialPairing() {
    #expect(PairingHTTP.maxBodyBytes == 8_192)
    #expect(PairingHTTP.maxTransferBodyBytes == 1_048_576)
    #expect(PairingHTTP.maxTransferMultipartBodyBytes > PairingHTTP.maxTransferBodyBytes)
    #expect(PairingHTTP.maxTransferRequestBytes > PairingHTTP.maxTransferMultipartBodyBytes)
    #expect(PairingHTTP.isMultipartFormData(contentType: transferContentType))
    #expect(!PairingHTTP.isMultipartFormData(contentType: "application/json"))
    #expect(PairingHTTP.multipartBoundary(from: transferContentType) == "englobed-boundary")
}

@Test func multipartParserReadsTokenAndJSONFile() {
    let fields = PairingHTTP.parseMultipart(
        body: transferBody(),
        contentType: transferContentType
    )

    #expect(fields?["k"] == Data("ABC123".utf8))
    #expect(fields?["file"] == Data("{\"schemaVersion\":9}".utf8))
}

@Test func multipartParserRejectsMissingDuplicateAndUnclosedFields() {
    let missingToken = multipartData([
        "--englobed-boundary\r\n",
        "Content-Disposition: form-data; name=\"file\"\r\n\r\n",
        "{}\r\n",
        "--englobed-boundary--\r\n",
    ])
    #expect(PairingHTTP.parseMultipart(body: missingToken, contentType: transferContentType) == nil)

    let duplicate = multipartData([
        "--englobed-boundary\r\n",
        "Content-Disposition: form-data; name=\"k\"\r\n\r\n",
        "ABC123\r\n",
        "--englobed-boundary\r\n",
        "Content-Disposition: form-data; name=\"k\"\r\n\r\n",
        "ABC123\r\n",
        "--englobed-boundary--\r\n",
    ])
    #expect(PairingHTTP.parseMultipart(body: duplicate, contentType: transferContentType) == nil)

    let unclosed = multipartData([
        "--englobed-boundary\r\n",
        "Content-Disposition: form-data; name=\"k\"\r\n\r\n",
        "ABC123\r\n",
    ])
    #expect(PairingHTTP.parseMultipart(body: unclosed, contentType: transferContentType) == nil)
    #expect(PairingHTTP.parseMultipart(body: transferBody(), contentType: "multipart/form-data") == nil)
}
